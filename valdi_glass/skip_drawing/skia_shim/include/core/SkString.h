#pragma once

#include <cstring>
#include <string>

class SkString {
public:
    SkString() = default;
    explicit SkString(const char* s) : _str(s ? s : "") {}
    SkString(const char* s, size_t len) : _str(s ? s : "", s ? len : 0) {}
    const char* c_str() const { return _str.c_str(); }
    size_t size() const { return _str.size(); }
    bool isEmpty() const { return _str.empty(); }
    void set(const char* s) { _str = s ? s : ""; }
    void set(const char* s, size_t len) { _str.assign(s ? s : "", s ? len : 0); }

private:
    std::string _str;
};
