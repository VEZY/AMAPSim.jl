#ifndef AMAPSIM_SHORT_PROFILE_REPLAY_HPP
#define AMAPSIM_SHORT_PROFILE_REPLAY_HPP
#include "oracle_trace.hpp"
#include <cmath>

// Deliberately stops at the FIRST initial nondifferentiation law. This is not
// a completed plant simulation or a general negative-binomial sampler.
struct OracleShortPrefix {
    bool enabled, replay, context, active, consumed, threshold_seen, ended;
    long axis_id, result;
    double time, reference_age, value, threshold;
    float n, p;
    long d;
    double expected[13];
    OracleShortPrefix() : enabled(false), replay(false), context(false), active(false),
        consumed(false), threshold_seen(false), ended(false), axis_id(0), result(0),
        time(0), reference_age(0), value(0), threshold(0), n(0), p(0), d(0) {}
};
inline void oracle_short_fail(const char *reason) {
    oracle_write("initialization_prefix_error",",\"reason\":\"%s\"",reason);
    std::fprintf(stderr,"C++ initialization prefix error: %s\n",reason);
    std::fflush(stderr); ::_exit(86);
}
inline OracleShortPrefix &oracle_short_state() {
    static OracleShortPrefix state;
    static bool initialized=false;
    if (!initialized) {
        initialized=true;
        const char *mode=std::getenv("AMAPSIM_ORACLE_SHORT_MODE");
        if (!mode || !*mode) return state;
        state.enabled=true;
        state.replay=std::strcmp(mode,"replay")==0;
        if (!state.replay && std::strcmp(mode,"record")!=0) oracle_short_fail("unsupported_mode");
        const char *path=std::getenv(state.replay?"AMAPSIM_ORACLE_SHORT_TAPE":"AMAPSIM_ORACLE_SHORT_VALUES");
        std::FILE *input=path?std::fopen(path,"r"):NULL;
        if (!input) oracle_short_fail("tape_open_failed");
        if (state.replay) {
            char line[1024]; bool found=false;
            while (std::fgets(line,sizeof(line),input)) {
                const char *cursor=line; while (*cursor==' ' || *cursor=='\t' || *cursor=='\r' || *cursor=='\n') ++cursor;
                if (!*cursor || *cursor=='#') continue;
                if (found) oracle_short_fail("replay_requires_exactly_one_row");
                char extra;
                const int count=std::sscanf(cursor,"%lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %c",
                    &state.expected[0],&state.expected[1],&state.expected[2],&state.expected[3],&state.expected[4],&state.expected[5],&state.expected[6],&state.expected[7],&state.expected[8],&state.expected[9],&state.expected[10],&state.expected[11],&state.expected[12],&extra);
                if (count!=13) oracle_short_fail("invalid_replay_columns");
                for (int i=0;i<13;++i) if (!std::isfinite(state.expected[i])) oracle_short_fail("nonfinite_replay_value");
                state.value=state.expected[12]; found=true;
            }
            if (!found) oracle_short_fail("empty_replay_tape");
        } else {
            char extra;
            if (std::fscanf(input,"%lf %c",&state.value,&extra)!=1) oracle_short_fail("record_requires_exactly_one_value");
        }
        const bool failed=std::ferror(input); std::fclose(input);
        if (failed || !std::isfinite(state.value) || state.value<0 || state.value>=1)
            oracle_short_fail("invalid_uniform_value");
    }
    return state;
}
inline void oracle_short_log(const char *kind,const char *tail) {
    const OracleShortPrefix &s=oracle_short_state();
    oracle_write(kind,",\"phase\":\"initial_nondifferentiation\",\"event_index\":0,\"axis_id\":%ld,\"time\":%.17g,\"gu_index_zero_based\":-1,\"cycle_index_zero_based\":-1,\"test_cursor_zero_based\":-1,\"role_code\":4,\"reference_age\":%.17g%s",s.axis_id,s.time,s.reference_age,tail);
}
inline void oracle_short_init_context(const void *axis,double time,double reference_age,int topo,int geo) {
    OracleShortPrefix &s=oracle_short_state(); if (!s.enabled) return;
    if (s.context || s.active || s.consumed || topo!=0 || geo!=0)
        oracle_short_fail("unsupported_initialization_scope");
    s.axis_id=oracle_axis_id(axis); s.time=time; s.reference_age=reference_age; s.context=true;
    if (s.axis_id!=1 || time!=0 || reference_age!=0) oracle_short_fail("unsupported_initialization_actor");
    oracle_short_log("initialization_context",",\"topology_simplification\":0,\"geometry_simplification\":0,\"growth_unit_available\":false");
}
inline void oracle_short_negative_begin(float n,float p,long d) {
    OracleShortPrefix &s=oracle_short_state(); if (!s.enabled) return;
    if (!s.context || s.active || s.consumed || n!=-1 || p!=1 || d!=0)
        oracle_short_fail("unsupported_first_initialization_law");
    s.n=n; s.p=p; s.d=d; s.active=true;
    oracle_short_log("negative_binomial_begin",",\"law_code\":3,\"n\":-1,\"p\":1,\"d\":0,\"success_parameter\":1");
}
inline bool oracle_short_replay_next(double &value) {
    OracleShortPrefix &s=oracle_short_state(); if (!s.enabled) return false;
    if (!s.context || !s.active || s.consumed) oracle_short_fail("unscoped_or_extra_uniform");
    oracle_short_log("initialization_draw_request",",\"law_code\":3,\"n\":-1,\"p\":1,\"d\":0,\"trial_index\":1");
    const double actual[12]={0,double(s.axis_id),s.time,-1,-1,-1,4,3,double(s.n),double(s.p),double(s.d),1};
    if (s.replay) for (int i=0;i<12;++i) if (s.expected[i]!=actual[i]) oracle_short_fail("first_draw_context_or_law_mismatch");
    s.consumed=true; value=s.value;
    char tail[160]; std::snprintf(tail,sizeof(tail),",\"draw_index\":1,\"law_code\":3,\"n\":-1,\"p\":1,\"d\":0,\"trial_index\":1,\"value\":%.17g",value);
    oracle_short_log("initialization_draw",tail); return true;
}
inline void oracle_short_threshold(double used) {
    OracleShortPrefix &s=oracle_short_state(); if (!s.enabled) return;
    if (!s.active || !s.consumed || s.threshold_seen) oracle_short_fail("unexpected_negative_binomial_threshold");
    s.threshold=used; s.threshold_seen=true;
    char tail[100]; std::snprintf(tail,sizeof(tail),",\"uniform_float\":%.17g",used);
    oracle_short_log("negative_binomial_threshold",tail);
}
inline void oracle_short_negative_end(float parameter,float probability,long shift,long result) {
    OracleShortPrefix &s=oracle_short_state(); if (!s.enabled) return;
    if (!s.active || !s.consumed || !s.threshold_seen || s.ended || parameter!=1 || probability!=1 || shift!=0)
        oracle_short_fail("unexpected_negative_binomial_completion");
    s.result=result; s.ended=true;
    char tail[180]; std::snprintf(tail,sizeof(tail),",\"law_code\":3,\"n\":%.17g,\"success_parameter\":%.17g,\"p\":%.17g,\"d\":%ld,\"result\":%ld,\"uniform_float\":%.17g",double(s.n),double(parameter),double(probability),shift,result,s.threshold);
    oracle_short_log("negative_binomial_end",tail);
}
inline void oracle_short_initialization_checkpoint(long assigned_result) {
    OracleShortPrefix &s=oracle_short_state(); if (!s.enabled) return;
    if (!s.context || !s.active || !s.consumed || !s.threshold_seen || !s.ended || assigned_result!=s.result)
        oracle_short_fail("incomplete_initialization_prefix");
    char tail[220]; std::snprintf(tail,sizeof(tail),",\"law_code\":3,\"n\":%.17g,\"p\":%.17g,\"d\":%ld,\"trial_index\":1,\"result\":%ld,\"uniform_count\":1,\"profile_completed\":false,\"stage_reached\":0,\"event_count\":0",double(s.n),double(s.p),s.d,assigned_result);
    oracle_short_log("initialization_checkpoint",tail);
    ::_exit(87); // Deliberate boundary before coercion, bud attachment or scheduling.
}
#endif
