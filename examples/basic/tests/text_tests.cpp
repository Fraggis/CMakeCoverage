#include "example/text.hpp"

int main()
{
    const auto normalized = example::normalize_label("Coverage Example");
    const auto empty = example::normalize_label("");

    return normalized == "coverage example" && empty.empty()
        ? 0
        : 1;
}
