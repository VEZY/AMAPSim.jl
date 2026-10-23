#ifndef AMAPSIM_GEOMETRY_PROFILES_OBSERVER_HPP
#define AMAPSIM_GEOMETRY_PROFILES_OBSERVER_HPP
#include "oracle_trace.hpp"
#include <vector>
#include <cmath>
class Plant;
struct OracleGeometryProfileState {
    bool active, in_alea;
    long draws, alea_calls, actor, first_draw, last_stream;
    OracleGeometryProfileState():active(false),in_alea(false),draws(0),alea_calls(0),actor(0),first_draw(0),last_stream(-1) {}
};
inline OracleGeometryProfileState &oracle_geometry_profile_state() {
    static OracleGeometryProfileState state; return state;
}
inline bool oracle_geometry_active() { return oracle_geometry_profile_state().active; }
inline long oracle_geometry_existing_axis(const void *axis) {
    std::map<const void *,long>::const_iterator i=oracle_axes().find(axis);
    return i==oracle_axes().end()?0:i->second;
}
inline double oracle_geometry_uniform(double value,int stream,int before,int after) {
    OracleGeometryProfileState &s=oracle_geometry_profile_state();
    if(s.active) {
        ++s.draws;s.last_stream=stream;
        oracle_write("geometry_uniform",",\"draw_index\":%ld,\"axis_id\":%ld,\"alea_call_index\":%ld,\"alea_draw_ordinal\":%ld,\"stream_index\":%d,\"counter_before\":%d,\"counter_after\":%d,\"value\":%.17g",s.draws,s.in_alea?s.actor:0,s.in_alea?s.alea_calls:0,s.in_alea?s.draws-s.first_draw:0,stream,before,after,value);
    }
    return value;
}
inline void oracle_geometry_alea_begin(const void *axis) {
    OracleGeometryProfileState &s=oracle_geometry_profile_state();if(!s.active)return;
    if(s.in_alea) { std::fprintf(stderr,"nested geometry alea observer\n");::_exit(87); }
    s.in_alea=true;++s.alea_calls;s.actor=oracle_geometry_existing_axis(axis);s.first_draw=s.draws;
}
inline void oracle_geometry_alea_end(float value) {
    OracleGeometryProfileState &s=oracle_geometry_profile_state();if(!s.active)return;
    if(!s.in_alea||s.draws-s.first_draw!=4) { std::fprintf(stderr,"geometry alea did not consume four uniforms\n");::_exit(87); }
    oracle_write("geometry_axis_random_draw",",\"axis_id\":%ld,\"alea_call_index\":%ld,\"draw_index\":%ld,\"draw_ordinal\":4,\"stream_index\":%ld,\"value\":%.17g",s.actor,s.alea_calls,s.draws,s.last_stream,double(value));
    s.in_alea=false;s.actor=0;
}
void oracle_geometry_capture(Plant *plant);
#endif
