#import "NeoValdiPlatformServices.h"

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>

#include "valdi_core/Cancelable.hpp"
#include "valdi_core/HTTPRequest.hpp"
#include "valdi_core/HTTPRequestManagerCompletion.hpp"
#include "valdi_core/HTTPResponse.hpp"
#include "valdi_core/cpp/Utils/StringCache.hpp"
#include "valdi_core/cpp/Utils/ValueMap.hpp"

#include <algorithm>
#include <string>
#include <string_view>

namespace valdi_glass::ios {

namespace {

constexpr NSUInteger kMaxBodyBytes = 128u * 1024u * 1024u;

NSString* toNSString(std::string_view text) {
    return [[NSString alloc] initWithBytes:text.data() length:text.size() encoding:NSUTF8StringEncoding] ?: @"";
}

Valdi::StringBox toStringBox(NSString* text) {
    return Valdi::StringCache::getGlobal().makeString(std::string_view(text.UTF8String ?: ""));
}

class UrlSessionRequest final : public snap::valdi_core::Cancelable {
public:
    explicit UrlSessionRequest(NSURLSessionTask* task) : _task(task) {}
    void cancel() override {
        [_task cancel];
    }

private:
    NSURLSessionTask* _task;
};

class UrlSessionRequestManager final : public snap::valdi_core::HTTPRequestManager {
public:
    std::shared_ptr<snap::valdi_core::Cancelable> performRequest(
        const snap::valdi_core::HTTPRequest& request,
        const std::shared_ptr<snap::valdi_core::HTTPRequestManagerCompletion>& completion) override {
        NSURL* url = [NSURL URLWithString:toNSString(request.url.toStringView())];
        if (url == nil) {
            completion->onFail("Not a URL");
            return std::make_shared<UrlSessionRequest>(nil);
        }
        NSMutableURLRequest* urlRequest = [NSMutableURLRequest requestWithURL:url];
        urlRequest.HTTPMethod = toNSString(request.method.toStringView());
        if (request.body.has_value()) {
            urlRequest.HTTPBody = [NSData dataWithBytes:request.body->data() length:request.body->size()];
        }
        if (request.headers.isMap()) {
            for (const auto& it : *request.headers.getMap()) {
                [urlRequest setValue:toNSString(it.second.toString()) forHTTPHeaderField:toNSString(it.first.toStringView())];
            }
        }

        const auto done = completion;
        NSURLSessionTask* task = [NSURLSession.sharedSession
            dataTaskWithRequest:urlRequest
              completionHandler:^(NSData* data, NSURLResponse* response, NSError* error) {
                  if (error != nil) {
                      if (error.code != NSURLErrorCancelled) {
                          done->onFail(error.localizedDescription.UTF8String ?: "The request failed");
                      }
                      return;
                  }
                  if (![response isKindOfClass:[NSHTTPURLResponse class]]) {
                      done->onFail("Not an HTTP response");
                      return;
                  }
                  if (data.length > kMaxBodyBytes) {
                      done->onFail("The response is too large");
                      return;
                  }
                  NSHTTPURLResponse* http = (NSHTTPURLResponse*)response;
                  auto headers = Valdi::makeShared<Valdi::ValueMap>();
                  for (NSString* name in http.allHeaderFields) {
                      (*headers)[toStringBox(name)] = Valdi::Value(toStringBox([http.allHeaderFields[name] description]));
                  }
                  auto body = Valdi::makeShared<Valdi::Bytes>();
                  body->assignData(static_cast<const Valdi::Byte*>(data.bytes), data.length);
                  done->onComplete(snap::valdi_core::HTTPResponse(
                      static_cast<int32_t>(http.statusCode), Valdi::Value(headers), Valdi::BytesView(body)));
              }];
        [task resume];
        return std::make_shared<UrlSessionRequest>(task);
    }
};

} // namespace

std::shared_ptr<snap::valdi_core::HTTPRequestManager> makeHttpRequestManager() {
    return std::make_shared<UrlSessionRequestManager>();
}

Valdi::Result<host::IHostPlatform::DecodedImage> decodeImage(const Valdi::BytesView& bytes, uint32_t maxSide) {
    @autoreleasepool {
        // Not copied: the source is gone before `bytes` is.
        NSData* data = [NSData dataWithBytesNoCopy:const_cast<Valdi::Byte*>(bytes.data()) length:bytes.size() freeWhenDone:NO];
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)data, nullptr);
        if (source == nullptr) return Valdi::Error("The system does not know this image format");
        // A "thumbnail" of up to maxSide is how ImageIO decodes to a bounded size, and the one way it
        // turns a photograph as its metadata says. It never enlarges.
        NSDictionary* options = @{
            (__bridge NSString*)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
            (__bridge NSString*)kCGImageSourceCreateThumbnailWithTransform: @YES,
            (__bridge NSString*)kCGImageSourceThumbnailMaxPixelSize: @(maxSide),
        };
        CGImageRef decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
        CFRelease(source);
        if (decoded == nullptr) return Valdi::Error("The system cannot decode this image");

        host::IHostPlatform::DecodedImage image;
        image.width = static_cast<uint32_t>(CGImageGetWidth(decoded));
        image.height = static_cast<uint32_t>(CGImageGetHeight(decoded));
        const size_t rowBytes = static_cast<size_t>(image.width) * 4u;
        image.rgba.resize(rowBytes * image.height);
        CGColorSpaceRef srgb = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef context = CGBitmapContextCreate(
            image.rgba.data(), image.width, image.height, 8, rowBytes, srgb,
            static_cast<uint32_t>(kCGImageAlphaPremultipliedLast) | static_cast<uint32_t>(kCGBitmapByteOrder32Big));
        CGColorSpaceRelease(srgb);
        if (context == nullptr) {
            CGImageRelease(decoded);
            return Valdi::Error("No memory to decode the image in");
        }
        CGContextSetBlendMode(context, kCGBlendModeCopy);
        CGContextDrawImage(context, CGRectMake(0, 0, image.width, image.height), decoded);
        CGContextRelease(context);
        CGImageRelease(decoded);

        // Core Graphics draws premultiplied colour.
        for (size_t i = 0; i < image.rgba.size(); i += 4) {
            const uint32_t alpha = image.rgba[i + 3];
            if (alpha == 0 || alpha == 255) continue;
            for (size_t c = 0; c < 3; ++c) {
                image.rgba[i + c] = static_cast<uint8_t>(std::min(255u, (image.rgba[i + c] * 255u + alpha / 2u) / alpha));
            }
        }
        return image;
    }
}

} // namespace valdi_glass::ios
