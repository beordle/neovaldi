#pragma once

#include "valdi_core/HTTPRequestManager.hpp"
#include "valdi_glass_host/IHostPlatform.hpp"

#include <memory>

// What the iOS host has from the system's own frameworks.
namespace valdi_glass::ios {

// NSURLSession, which bounds how many requests it makes to a host at a time.
std::shared_ptr<snap::valdi_core::HTTPRequestManager> makeHttpRequestManager();

// ImageIO. Called from any thread, which it keeps busy meanwhile.
Valdi::Result<host::IHostPlatform::DecodedImage> decodeImage(const Valdi::BytesView& bytes, uint32_t maxSide);

} // namespace valdi_glass::ios
