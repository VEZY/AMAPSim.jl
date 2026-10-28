#pragma once
#include <chrono>
#include <ctime>
inline double &equivalent_parse_cpu_seconds() { static double value=0.; return value; }
inline double &equivalent_parse_seconds() { static double value=0.; return value; }
struct EquivalentParseTimer {
    std::chrono::steady_clock::time_point start;
    std::clock_t cpu_start;
    EquivalentParseTimer():start(std::chrono::steady_clock::now()),cpu_start(std::clock()) {}
    ~EquivalentParseTimer() {
        equivalent_parse_cpu_seconds()+=double(std::clock()-cpu_start)/CLOCKS_PER_SEC;
        equivalent_parse_seconds()+=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
    }
};
#pragma once
#include <cmath>
// GNU finite(double) is not exposed by Darwin's C++ math headers.
inline int finite(double value) { return std::isfinite(value); }
