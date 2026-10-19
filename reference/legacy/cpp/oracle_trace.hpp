#ifndef AMAPSIM_ORACLE_TRACE_HPP
#define AMAPSIM_ORACLE_TRACE_HPP
#include <cstdio>
#include <cstdlib>
#include <cstdarg>
#include <cstring>
#include <map>
#include <unistd.h>
inline std::FILE *oracle_stream() {
    static std::FILE *stream = []() -> std::FILE * { const char *p=std::getenv("AMAPSIM_ORACLE_TRACE"); return p && *p ? std::fopen(p,"w") : NULL; }();
    return stream;
}
inline std::map<const void *,long> &oracle_axes() {
    static std::map<const void *,long> ids;
    return ids;
}
inline long oracle_new_axis_id(const void *p) {
    static long next=0;
    const long id=++next; oracle_axes()[p]=id; return id;
}
inline long oracle_axis_id(const void *p) {
    if (!p) return 0;
    std::map<const void *,long> &ids=oracle_axes();
    std::map<const void *,long>::iterator it=ids.find(p);
    if (it!=ids.end()) return it->second;
    return oracle_new_axis_id(p);
}
inline long oracle_next_event() { static long n=0; return ++n; }
struct OracleGrowthObservation {
    int main_test_created;
    int main_growth_unit_test_index_zero_based;
    OracleGrowthObservation() : main_test_created(0), main_growth_unit_test_index_zero_based(-1) {}
};
inline OracleGrowthObservation &oracle_growth_observation() {
    static OracleGrowthObservation observation;
    return observation;
}
inline void oracle_reset_growth_observation() {
    oracle_growth_observation()=OracleGrowthObservation();
}
inline void oracle_write(const char *kind,const char *format,...) {
    std::FILE *out=oracle_stream(); if(!out) return;
    std::fprintf(out,"{\"schema_version\":1,\"record_kind\":\"%s\"",kind);
    va_list args;va_start(args,format);std::vfprintf(out,format,args);va_end(args);
    std::fputs("}\n",out);std::fflush(out);
}
#endif
