#ifndef AMAPSIM_BINOMIAL_REPLAY_HPP
#define AMAPSIM_BINOMIAL_REPLAY_HPP

#include "oracle_trace.hpp"
#include <cerrno>
#include <cctype>
#include <cmath>

// Opt-in two-uniform tape for one positive binodec(2,.5,0). The historical
// generator and transformations are followed when the environment is absent.
struct OracleBinomialReplay {
    bool enabled, active, finished;
    int consumed, trials, successes, binomial_count;
    double values[2];
    float requested_n;
    OracleBinomialReplay() : enabled(false), active(false), finished(false),
        consumed(0), trials(0), successes(0), binomial_count(0), requested_n(0) {
        values[0] = values[1] = 0;
    }
};

inline void oracle_binomial_fail(const char *reason, int consumed) {
    oracle_write("uniform_tape_error", ",\"reason\":\"%s\",\"consumed\":%d", reason, consumed);
    std::fprintf(stderr, "C++ binomial replay error: %s\n", reason);
    std::fflush(stderr);
    ::_exit(86);
}

inline OracleBinomialReplay &oracle_binomial_state() {
    static OracleBinomialReplay state;
    static bool initialized = false;
    if (!initialized) {
        initialized = true;
        const char *path = std::getenv("AMAPSIM_ORACLE_BINOMIAL_TAPE");
        if (!path || !*path) return state;
        state.enabled = true;
        std::FILE *input = std::fopen(path, "rb");
        if (!input) oracle_binomial_fail("tape_open_failed", 0);
        char text[256];
        const size_t length = std::fread(text, 1, sizeof(text)-1, input);
        const bool oversized = std::fgetc(input) != EOF;
        const bool failed = std::ferror(input);
        std::fclose(input);
        if (failed || oversized) oracle_binomial_fail("invalid_tape_size", 0);
        text[length] = '\0';
        if (std::strlen(text) != length) oracle_binomial_fail("invalid_tape_text", 0);
        char *cursor = text;
        for (int i=0; i<2; ++i) {
            char *end = NULL;
            errno = 0;
            state.values[i] = std::strtod(cursor, &end);
            if (end == cursor || errno || !std::isfinite(state.values[i]) ||
                state.values[i] < 0 || state.values[i] >= 1)
                oracle_binomial_fail("invalid_tape_value", 0);
            if (*end && !std::isspace(static_cast<unsigned char>(*end)))
                oracle_binomial_fail("invalid_tape_separator", 0);
            cursor = end;
            while (*cursor && std::isspace(static_cast<unsigned char>(*cursor))) ++cursor;
        }
        if (*cursor) oracle_binomial_fail("tape_requires_exactly_two_values", 0);
    }
    return state;
}

inline void oracle_binomial_begin(float n, float p, long d) {
    OracleBinomialReplay &state = oracle_binomial_state();
    if (!state.enabled || p <= 0 || p >= 1) return;
    if (state.active || state.finished || state.binomial_count || state.consumed ||
        n != 2.0f || p != 0.5f || d != 0)
        oracle_binomial_fail("unexpected_positive_binomial", state.consumed);
    state.active = true;
    state.requested_n = n;
    oracle_write("positive_binomial_begin", ",\"n\":%.17g,\"p\":%.17g,\"d\":%ld", double(n), double(p), d);
}

inline bool oracle_binomial_replay_next(double &value) {
    OracleBinomialReplay &state = oracle_binomial_state();
    if (!state.enabled) return false;
    if (!state.active || state.finished || state.consumed >= 2 || state.consumed != state.trials)
        oracle_binomial_fail("tape_exhausted_or_unscoped_draw", state.consumed);
    value = state.values[state.consumed++];
    oracle_write("uniform_draw", ",\"draw_index\":%d,\"value\":%.17g", state.consumed, value);
    return true;
}

inline void oracle_binomial_trial(float p, float used, long result) {
    OracleBinomialReplay &state = oracle_binomial_state();
    if (!state.enabled) return;
    if (!state.active || state.finished || state.consumed != state.trials+1 ||
        state.trials >= 2 || p != 0.5f || used != static_cast<float>(state.values[state.trials]) ||
        result != (used < p ? 1 : 0))
        oracle_binomial_fail("unexpected_bernoulli_trial", state.consumed);
    ++state.trials;
    state.successes += int(result);
    oracle_write("binomial_trial", ",\"trial_index\":%d,\"p\":%.17g,\"uniform_float\":%.17g,\"result\":%ld",
                 state.trials, double(p), double(used), result);
}

inline void oracle_binomial_end(float rounded_n, float p, long d, long successes, long result) {
    OracleBinomialReplay &state = oracle_binomial_state();
    if (!state.enabled || p <= 0 || p >= 1) return;
    if (!state.active || state.finished || state.trials != 2 || state.consumed != 2 ||
        rounded_n != 2.0f || p != 0.5f || d != 0 || successes != state.successes || result != successes+d)
        oracle_binomial_fail("incomplete_positive_binomial", state.consumed);
    state.active = false;
    ++state.binomial_count;
    oracle_write("positive_binomial_draw", ",\"n\":%.17g,\"rounded_n\":%.17g,\"p\":%.17g,\"d\":%ld,\"trial_count\":%d,\"success_count\":%ld,\"result\":%ld",
                 double(state.requested_n), double(rounded_n), double(p), d, state.trials, successes, result);
}

inline void oracle_binomial_replay_finish() {
    OracleBinomialReplay &state = oracle_binomial_state();
    if (!state.enabled) return;
    if (state.finished || state.active || state.consumed != 2 || state.trials != 2 || state.binomial_count != 1)
        oracle_binomial_fail("unconsumed_tape_or_incomplete_binomial", state.consumed);
    state.finished = true;
    oracle_write("uniform_tape_complete", ",\"provided\":2,\"consumed\":2,\"binomial_count\":1,\"trial_count\":2");
}

#endif
