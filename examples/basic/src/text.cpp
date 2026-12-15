#include "example/text.hpp"

#include <algorithm>
#include <cctype>

namespace example {

std::string normalize_label(const std::string& value)
{
    if (value.empty()) {
        return {};
    }

    std::string result = value;
    std::transform(result.begin(), result.end(), result.begin(),
        [](unsigned char ch) {
            return static_cast<char>(std::tolower(ch));
        });
    return result;
}

} // namespace example
