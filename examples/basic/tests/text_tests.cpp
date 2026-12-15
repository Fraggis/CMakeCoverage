#include "example/text.hpp"

int main()
{
    return example::normalize_label("Coverage Example") == "coverage example"
        ? 0
        : 1;
}
