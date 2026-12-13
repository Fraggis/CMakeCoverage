#include "example/math.hpp"

int main()
{
    return example::classify(-7) == -1 &&
           example::classify(0) == 0 &&
           example::classify(12) == 1
        ? 0
        : 1;
}
