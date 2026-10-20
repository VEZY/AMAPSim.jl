#ifndef AMAPSIM_MIXED_REPLAY_HPP
#define AMAPSIM_MIXED_REPLAY_HPP
#include "oracle_trace.hpp"
#include <cerrno>
#include <cctype>
#include <cmath>

struct OracleMixedRow {
    long event_index, axis_id, d;
    double time, n, p, value;
    int gu, cycle, cursor, role, law, trial;
};
struct OracleMixedContext {
    long event_index, axis_id;
    double time;
    int gu, cycle, cursor, role, gu_test_count, axis_test_count;
    OracleMixedContext() : event_index(0), axis_id(0), time(0), gu(-1),
        cycle(-1), cursor(-1), role(0), gu_test_count(0), axis_test_count(0) {}
};
struct OracleMixedReplay {
    bool enabled, context_valid, binomial_active, bernoulli_pending, finished;
    int provided, consumed, trials, successes, binomial_count, bernoulli_count;
    double last_value;
    float probability, requested_n;
    OracleMixedRow rows[64];
    OracleMixedContext context;
    OracleMixedReplay() : enabled(false), context_valid(false), binomial_active(false),
        bernoulli_pending(false), finished(false), provided(0), consumed(0), trials(0),
        successes(0), binomial_count(0), bernoulli_count(0), last_value(0),
        probability(0), requested_n(0) {}
};
inline void oracle_mixed_fail(const char *reason, int consumed) {
    oracle_write("mixed_tape_error", ",\"reason\":\"%s\",\"consumed\":%d", reason, consumed);
    std::fprintf(stderr,"C++ mixed replay error: %s\n",reason);
    std::fflush(stderr);
    ::_exit(86);
}
inline OracleMixedReplay &oracle_mixed_state() {
    static OracleMixedReplay state;
    static bool initialized=false;
    if (!initialized) {
        initialized=true;
        const char *path=std::getenv("AMAPSIM_ORACLE_MIXED_TAPE");
        if (!path || !*path) return state;
        state.enabled=true;
        std::FILE *input=std::fopen(path,"rb");
        if (!input) oracle_mixed_fail("tape_open_failed",0);
        char text[8192];
        const size_t length=std::fread(text,1,sizeof(text)-1,input);
        const bool oversized=std::fgetc(input)!=EOF;
        const bool failed=std::ferror(input);
        std::fclose(input);
        text[length]='\0';
        if (failed || oversized || std::strlen(text)!=length)
            oracle_mixed_fail("invalid_tape_text_or_size",0);
        char *save=NULL;
        for (char *line=::strtok_r(text,"\n",&save); line; line=::strtok_r(NULL,"\n",&save)) {
            while (*line && std::isspace(static_cast<unsigned char>(*line))) ++line;
            if (!*line || *line=='#') continue;
            if (state.provided==64) oracle_mixed_fail("too_many_tape_rows",0);
            OracleMixedRow &r=state.rows[state.provided];
            int pos=0;
            const int fields=std::sscanf(line,"%ld %ld %lf %d %d %d %d %d %lf %lf %ld %d %lf %n",
                &r.event_index,&r.axis_id,&r.time,&r.gu,&r.cycle,&r.cursor,&r.role,
                &r.law,&r.n,&r.p,&r.d,&r.trial,&r.value,&pos);
            while (line[pos] && std::isspace(static_cast<unsigned char>(line[pos]))) ++pos;
            if (fields!=13 || line[pos] || r.event_index<1 || r.axis_id<1 ||
                !std::isfinite(r.time) || r.time<=0 || r.gu<0 || r.cycle<0 || r.cursor< -1 ||
                !std::isfinite(r.value) || r.value<0 || r.value>=1 || r.p!=.5 || r.d!=0 ||
                !((r.role==1 && r.law==1 && r.n==2 && (r.trial==1 || r.trial==2)) ||
                  ((r.role==2 || r.role==3) && r.law==2 && r.n==1 && r.trial==1)))
                oracle_mixed_fail("invalid_tape_row",0);
            ++state.provided;
        }
        if (!state.provided) oracle_mixed_fail("empty_tape",0);
    }
    return state;
}
inline void oracle_mixed_log(const char *kind,const char *tail) {
    OracleMixedReplay &s=oracle_mixed_state();
    const OracleMixedContext &c=s.context;
    oracle_write(kind,",\"event_index\":%ld,\"axis_id\":%ld,\"time\":%.17g,\"gu_index_zero_based\":%d,\"cycle_index_zero_based\":%d,\"test_cursor_zero_based\":%d,\"role_code\":%d,\"gu_test_count\":%d,\"axis_test_count\":%d%s",
        c.event_index,c.axis_id,c.time,c.gu,c.cycle,c.cursor,c.role,c.gu_test_count,c.axis_test_count,tail);
}
inline void oracle_mixed_event_begin(long event_index,long axis_id,double time) {
    OracleMixedReplay &s=oracle_mixed_state();
    if (!s.enabled) return;
    if (s.context_valid || s.binomial_active || s.bernoulli_pending || s.finished)
        oracle_mixed_fail("unfinished_law_at_next_event",s.consumed);
    s.context=OracleMixedContext();
    s.context.event_index=event_index;
    s.context.axis_id=axis_id;
    s.context.time=time;
}
template<class Axis> inline void oracle_mixed_set_context(int role,Axis *axis) {
    OracleMixedReplay &s=oracle_mixed_state();
    if (!s.enabled) return;
    if (s.context_valid || s.binomial_active || s.bernoulli_pending ||
        s.context.axis_id!=oracle_axis_id(axis) || axis->getGuNumber()<=0)
        oracle_mixed_fail("invalid_source_context",s.consumed);
    s.context.gu=axis->getCurrentGuIndex();
    s.context.cycle=int(axis->getCurrentCycleIndexWithinGu());
    s.context.cursor=axis->getTestIndexWithinGu();
    s.context.gu_test_count=axis->getTestNumberWithinGu();
    s.context.axis_test_count=axis->getTestNumberWithinBranch();
    s.context.role=role;
    s.context_valid=true;
}
inline void oracle_mixed_binomial_begin(float n,float p,long d) {
    OracleMixedReplay &s=oracle_mixed_state();
    if (!s.enabled || p<=0 || p>=1) return;
    if (!s.context_valid || s.context.role!=1 || s.binomial_active || s.bernoulli_pending ||
        s.finished || n!=2 || p!=.5f || d!=0)
        oracle_mixed_fail("unexpected_positive_binomial",s.consumed);
    s.binomial_active=true; s.trials=0; s.successes=0; s.requested_n=n;
    char tail[160]; std::snprintf(tail,sizeof(tail),",\"n\":%.17g,\"p\":%.17g,\"d\":%ld",double(n),double(p),d);
    oracle_mixed_log("mixed_binomial_begin",tail);
}
inline void oracle_mixed_bernoulli_begin(float p) {
    OracleMixedReplay &s=oracle_mixed_state();
    if (!s.enabled) return;
    if (p<=0 || p>=1) {
        if (!s.binomial_active && s.context_valid && (s.context.role==2 || s.context.role==3)) s.context_valid=false;
        return;
    }
    if (!s.context_valid || s.bernoulli_pending || s.finished || p!=.5f ||
        (!s.binomial_active && s.context.role!=2 && s.context.role!=3))
        oracle_mixed_fail("unexpected_bernoulli_context",s.consumed);
    s.bernoulli_pending=true; s.probability=p;
}
inline bool oracle_mixed_replay_next(double &value) {
    OracleMixedReplay &s=oracle_mixed_state();
    if (!s.enabled) return false;
    if (!s.context_valid || !s.bernoulli_pending || s.finished)
        oracle_mixed_fail("unscoped_random_request",s.consumed);
    const OracleMixedContext &c=s.context;
    const int law=s.binomial_active?1:2, trial=s.binomial_active?s.trials+1:1;
    const double n=s.binomial_active?s.requested_n:1;
    char tail[200]; std::snprintf(tail,sizeof(tail),",\"law_code\":%d,\"n\":%.17g,\"p\":%.17g,\"d\":0,\"trial_index\":%d",law,n,double(s.probability),trial);
    oracle_mixed_log("mixed_draw_request",tail);
    if (s.consumed==s.provided) oracle_mixed_fail("tape_exhausted",s.consumed);
    const OracleMixedRow &r=s.rows[s.consumed];
    if (r.event_index!=c.event_index || r.axis_id!=c.axis_id || r.time!=c.time ||
        r.gu!=c.gu || r.cycle!=c.cycle || r.cursor!=c.cursor || r.role!=c.role ||
        r.law!=law || r.n!=n || r.p!=s.probability || r.d!=0 || r.trial!=trial)
        oracle_mixed_fail("draw_context_or_law_mismatch",s.consumed);
    value=s.last_value=r.value;
    ++s.consumed;
    std::snprintf(tail,sizeof(tail),",\"draw_index\":%d,\"law_code\":%d,\"n\":%.17g,\"p\":%.17g,\"d\":0,\"trial_index\":%d,\"value\":%.17g",s.consumed,law,n,double(s.probability),trial,value);
    oracle_mixed_log("mixed_draw",tail);
    return true;
}
inline void oracle_mixed_bernoulli_result(float p,float used,long result) {
    OracleMixedReplay &s=oracle_mixed_state();
    if (!s.enabled) return;
    if (!s.context_valid || !s.bernoulli_pending || p!=s.probability ||
        used!=static_cast<float>(s.last_value) || result!=(used<p?1:0))
        oracle_mixed_fail("unexpected_bernoulli_result",s.consumed);
    const int law=s.binomial_active?1:2, trial=s.binomial_active?s.trials+1:1;
    char tail[180]; std::snprintf(tail,sizeof(tail),",\"law_code\":%d,\"p\":%.17g,\"trial_index\":%d,\"uniform_float\":%.17g,\"result\":%ld",law,double(p),trial,double(used),result);
    oracle_mixed_log(s.binomial_active?"mixed_trial":"mixed_bernoulli",tail);
    s.bernoulli_pending=false;
    if (s.binomial_active) { ++s.trials; s.successes+=int(result); }
    else { ++s.bernoulli_count; s.context_valid=false; }
}
inline void oracle_mixed_binomial_end(float rounded_n,float p,long d,long successes,long result) {
    OracleMixedReplay &s=oracle_mixed_state();
    if (!s.enabled) return;
    if (p<=0 || p>=1) {
        if (s.context_valid && s.context.role==1) s.context_valid=false;
        return;
    }
    if (!s.binomial_active || s.bernoulli_pending || s.trials!=2 || rounded_n!=2 || p!=.5f || d!=0 ||
        successes!=s.successes || result!=successes+d)
        oracle_mixed_fail("incomplete_positive_binomial",s.consumed);
    char tail[200]; std::snprintf(tail,sizeof(tail),",\"n\":%.17g,\"rounded_n\":%.17g,\"p\":%.17g,\"d\":%ld,\"trial_count\":%d,\"success_count\":%ld,\"result\":%ld",double(s.requested_n),double(rounded_n),double(p),d,s.trials,successes,result);
    oracle_mixed_log("mixed_binomial",tail);
    ++s.binomial_count; s.binomial_active=false; s.context_valid=false;
}
inline void oracle_mixed_replay_finish() {
    OracleMixedReplay &s=oracle_mixed_state();
    if (!s.enabled) return;
    if (s.finished || s.context_valid || s.binomial_active || s.bernoulli_pending || s.consumed!=s.provided)
        oracle_mixed_fail("leftover_tape_or_unfinished_law",s.consumed);
    s.finished=true;
    oracle_write("mixed_tape_complete",",\"provided\":%d,\"consumed\":%d,\"binomial_count\":%d,\"bernoulli_count\":%d",s.provided,s.consumed,s.binomial_count,s.bernoulli_count);
}
#endif
