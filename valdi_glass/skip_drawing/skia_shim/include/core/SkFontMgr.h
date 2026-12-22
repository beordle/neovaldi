#pragma once

#include "include/core/SkData.h"
#include "include/core/SkFontStyle.h"
#include "include/core/SkRefCnt.h"
#include "include/core/SkStream.h"
#include "include/core/SkString.h"
#include "include/core/SkTypeface.h"

class SkFontStyleSet : public SkRefCnt {
public:
    virtual int count() = 0;
    virtual void getStyle(int index, SkFontStyle*, SkString* style) = 0;
    virtual sk_sp<SkTypeface> createTypeface(int index) = 0;
    virtual sk_sp<SkTypeface> matchStyle(const SkFontStyle& pattern) = 0;
};

class SkFontMgr : public SkRefCnt {
public:
    virtual int countFamilies() const = 0;
    virtual void getFamilyName(int index, SkString* familyName) const = 0;
    virtual sk_sp<SkFontStyleSet> createStyleSet(int index) const = 0;
    virtual sk_sp<SkFontStyleSet> matchFamily(const char familyName[]) const = 0;
    virtual sk_sp<SkTypeface> matchFamilyStyle(const char familyName[], const SkFontStyle&) const = 0;
    virtual sk_sp<SkTypeface> matchFamilyStyleCharacter(const char familyName[],
                                                        const SkFontStyle&,
                                                        const char* bcp47[],
                                                        int bcp47Count,
                                                        SkUnichar character) const = 0;
    virtual sk_sp<SkTypeface> makeFromData(sk_sp<SkData>, int ttcIndex = 0) const = 0;
    virtual sk_sp<SkTypeface> makeFromFile(const char path[], int ttcIndex = 0) const = 0;

    static sk_sp<SkFontMgr> MakeSkipSystemFontMgr();
};
