#ifndef AMAPSIM_UNIFORM_REPLAY_HPP
#define AMAPSIM_UNIFORM_REPLAY_HPP

#include "oracle_trace.hpp"
#include <cerrno>
#include <cctype>
#include <cmath>

// Opt-in, one-value tape for the bounded survival prototype. No generator state
// or original random transformation changes when the environment is absent.
struct OracleUniformReplay {
    bool enabled;
    bool consumed;
    bool finished;
    int bernoulli_count;
    double value;
    OracleUniformReplay() : enabled(false), consumed(false), finished(false),
                            bernoulli_count(0), value(0) {}
};

inline void oracle_uniform_fail(const char *reason, int consumed) {
    oracle_write("uniform_tape_error", ",\"reason\":\"%s\",\"consumed\":%d", reason, consumed);
    std::fprintf(stderr, "C++ uniform replay error: %s\n", reason);
    std::fflush(stderr);
    ::_exit(86);
}

inline OracleUniformReplay &oracle_uniform_state() {
    static OracleUniformReplay state;
    static bool initialized = false;
    if (!initialized) {
        initialized = true;
        const char *path = std::getenv("AMAPSIM_ORACLE_UNIFORM_TAPE");
        if (!path || !*path) return state;
        state.enabled = true;
        std::FILE *input = std::fopen(path, "rb");
        if (!input) oracle_uniform_fail("tape_open_failed", 0);
        char text[128];
        const size_t length = std::fread(text, 1, sizeof(text)-1, input);
        const bool oversized = std::fgetc(input) != EOF;
        const bool failed = std::ferror(input);
        std::fclose(input);
        if (failed || oversized) oracle_uniform_fail("invalid_tape_size", 0);
        text[length] = '\0';
        char *end = NULL;
        errno = 0;
        state.value = std::strtod(text, &end);
        if (end == text || errno || !std::isfinite(state.value) ||
            state.value < 0 || state.value >= 1)
            oracle_uniform_fail("invalid_tape_value", 0);
        while (*end && std::isspace(static_cast<unsigned char>(*end))) ++end;
        if (*end || std::strlen(text) != length)
            oracle_uniform_fail("tape_requires_exactly_one_value", 0);
    }
    return state;
}

inline bool oracle_uniform_replay_next(double &value) {
    OracleUniformReplay &state = oracle_uniform_state();
    if (!state.enabled) return false;
    if (state.consumed || state.finished) oracle_uniform_fail("tape_exhausted", 1);
    state.consumed = true;
    value = state.value;
    oracle_write("uniform_draw", ",\"draw_index\":1,\"value\":%.17g", value);
    return true;
}

inline void oracle_uniform_replay_bernoulli(float p, float used, long result) {
    OracleUniformReplay &state = oracle_uniform_state();
    if (!state.enabled) return;
    if (!state.consumed || state.finished || state.bernoulli_count || p != 0.5f ||
        used != static_cast<float>(state.value))
        oracle_uniform_fail("unexpected_bernoulli_request", state.consumed ? 1 : 0);
    ++state.bernoulli_count;
    oracle_write("bernoulli_draw", ",\"p\":%.17g,\"uniform_float\":%.17g,\"result\":%ld",
                 double(p), double(used), result);
}

inline void oracle_uniform_replay_finish() {
    OracleUniformReplay &state = oracle_uniform_state();
    if (!state.enabled) return;
    if (!state.consumed) oracle_uniform_fail("unconsumed_tape_value", 0);
    if (state.finished || state.bernoulli_count != 1)
        oracle_uniform_fail("incomplete_bernoulli_observation", 1);
    state.finished = true;
    oracle_write("uniform_tape_complete", ",\"provided\":1,\"consumed\":1,\"bernoulli_count\":1");
}

#endif
