#include "example/math.hpp"

namespace example {

int classify(int value)
{
    if (value < 0) {
        return -1;
    }
    if (value == 0) {
        return 0;
    }
    return 1;
}

bool is_even(int value)
{
    return value % 2 == 0;
}

} // namespace example
