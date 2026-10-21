#ifndef AMAPSIM_AXILLARY_REPLAY_HPP
#define AMAPSIM_AXILLARY_REPLAY_HPP
#include "oracle_trace.hpp"
#include <cmath>
#include <vector>
#include <set>

// Opt-in source observer: negative endpoint residences and delayed-type1 axillary
// Bernoulli Float32(.4) only. Other active stochastic laws stop before Random.
struct OracleEndpoint {
    bool enabled,replay,active,threshold_seen,axillary_scope,axillary_active;
    long lp,slot,size,mechanism; double bearer_age,bernoulli_p;
    long event,actor,gu,cycle,site,role,used,result;
    double time,query,current,birth,threshold;
    std::vector<double> values;
    std::vector<std::vector<double> > tape;
    std::set<const void *> constructing;
    OracleEndpoint():enabled(false),replay(false),active(false),threshold_seen(false),event(0),actor(0),gu(-1),cycle(-1),site(-1),role(0),used(0),result(0),time(0),query(0),current(0),birth(0),threshold(0) { axillary_scope=axillary_active=false;lp=slot=size=mechanism=0;bearer_age=bernoulli_p=0; }
};
inline OracleEndpoint &oracle_endpoint_state();
inline void oracle_endpoint_fail(const char *reason) {
    oracle_write("endpoint_replay_error",",\"reason\":\"%s\"",reason);
    std::fprintf(stderr,"endpoint replay error: %s\n",reason); ::_exit(86);
}
inline OracleEndpoint &oracle_endpoint_state() {
    static OracleEndpoint s; static bool initialized=false;
    if (!initialized) {
        initialized=true; const char *mode=std::getenv("AMAPSIM_ENDPOINT_MODE");
        if (!mode || !*mode) return s;
        s.enabled=true; s.replay=std::strcmp(mode,"replay")==0;
        if (!s.replay && std::strcmp(mode,"record")!=0) oracle_endpoint_fail("unsupported_mode");
        const char *path=std::getenv(s.replay?"AMAPSIM_ENDPOINT_TAPE":"AMAPSIM_ENDPOINT_VALUES");
        std::FILE *f=path?std::fopen(path,"r"):NULL; if(!f) oracle_endpoint_fail("tape_open_failed");
        char line[2048];
        while(std::fgets(line,sizeof(line),f)) {
            const char *p=line; while(*p==' '||*p=='\t'||*p=='\r'||*p=='\n')++p;
            if(!*p||*p=='#')continue;
            if(std::strlen(line)>=sizeof(line)-1) oracle_endpoint_fail("long_tape_line");
            std::vector<double> row(s.replay?20:1); char extra;
            int count=s.replay?std::sscanf(p,"%lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %lf %c",&row[0],&row[1],&row[2],&row[3],&row[4],&row[5],&row[6],&row[7],&row[8],&row[9],&row[10],&row[11],&row[12],&row[13],&row[14],&row[15],&row[16],&row[17],&row[18],&row[19],&extra):std::sscanf(p,"%lf %c",&row[0],&extra);
            if(count!=int(row.size()))oracle_endpoint_fail("invalid_columns");
            for(size_t i=0;i<row.size();++i)if(!std::isfinite(row[i]))oracle_endpoint_fail("nonfinite_value");
            const double u=row[s.replay?12:0]; if(u<0||u>=1)oracle_endpoint_fail("invalid_uniform");
            if(s.values.size()>=256)oracle_endpoint_fail("uniform_budget_exceeded");
            s.values.push_back(u); if(s.replay)s.tape.push_back(row);
        }
        bool bad=std::ferror(f);std::fclose(f);if(bad)oracle_endpoint_fail("read_failed");
    } return s;
}
inline void oracle_endpoint_context_log(const char *kind,const char *tail) {
    const OracleEndpoint &s=oracle_endpoint_state();
    oracle_write(kind,",\"event_index\":%ld,\"axis_id\":%ld,\"time\":%.17g,\"gu_index_zero_based\":%ld,\"cycle_index_zero_based\":%ld,\"test_cursor_zero_based\":%ld,\"role_code\":%ld,\"query_reference_age\":%.17g,\"current_reference_age\":%.17g,\"birth_time\":%.17g,\"lateral_production_index\":%ld,\"whorl_slot\":%ld,\"whorl_size\":%ld,\"mechanism_source_code\":%ld,\"bearer_reference_age\":%.17g,\"probability_0\":0,\"probability_1\":0,\"probability_2\":0,\"categorical_old_state\":-1%s",s.event,s.actor,s.time,s.gu,s.cycle,s.site,s.role,s.query,s.current,s.birth,s.lp,s.slot,s.size,s.mechanism,s.bearer_age,tail);
}
inline void oracle_axillary_context(const void *axis,double time,double birth,double current,double bearer,long gu,long cycle,long site,long lp,long slot,long size,long mechanism) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(s.active||s.axillary_scope||s.axillary_active)oracle_endpoint_fail("nested_axillary_scope");
    s.actor=oracle_axis_id(axis);s.time=time;s.birth=birth;s.current=current;s.query=bearer;s.bearer_age=bearer;
    s.gu=gu;s.cycle=cycle;s.site=site;s.role=6;s.lp=lp;s.slot=slot;s.size=size;s.mechanism=mechanism;s.axillary_scope=true;
}
inline void oracle_axillary_clear() {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(s.axillary_active)oracle_endpoint_fail("unfinished_axillary_law");
    s.axillary_scope=false;s.role=0;s.lp=s.slot=s.size=s.mechanism=0;
}
inline bool oracle_endpoint_constructing(const void *axis) { return oracle_endpoint_state().constructing.count(axis)>0; }
inline void oracle_endpoint_residence(const void *axis,double birth,double current,double query,long role,long gu,long cycle,long site,int topo,int geo) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(s.active||topo!=0||geo!=0)oracle_endpoint_fail("invalid_residence_scope");
    if(role==4&&!s.constructing.insert(axis).second)oracle_endpoint_fail("duplicate_constructor_context");
    s.actor=(role==4?oracle_new_axis_id(axis):oracle_axis_id(axis));s.birth=birth;s.current=current;s.query=query;s.role=role;s.gu=gu;s.cycle=cycle;s.site=site;s.lp=s.slot=s.size=s.mechanism=0;s.bearer_age=-1;
    oracle_endpoint_context_log("residence_context",",\"topology_simplification\":0,\"geometry_simplification\":0");
}
inline void oracle_endpoint_event(long event,const void *axis,double time) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(s.active)oracle_endpoint_fail("open_law_at_event");
    s.event=event;s.actor=oracle_axis_id(axis);s.time=time;s.role=0;
    if(event>512){oracle_write("endpoint_terminal",",\"requested_stage\":2,\"stop_kind\":\"event_budget\",\"profile_completed\":false,\"uniform_count\":%ld,\"event_count\":512",s.used);::_exit(89);}
}
inline void oracle_endpoint_unsupported(const char *law,double n,double p,long d) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    char tail[240];std::snprintf(tail,sizeof(tail),",\"requested_stage\":2,\"stop_kind\":\"unsupported_random\",\"law\":\"%s\",\"n\":%.17g,\"p\":%.17g,\"d\":%ld,\"uniform_count\":%ld,\"profile_completed\":false",law,n,p,d,s.used);
    oracle_endpoint_context_log("endpoint_terminal",tail);::_exit(88);
}
inline void oracle_endpoint_negative_begin(float n,float p,long d) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(s.active)oracle_endpoint_fail("nested_negative_law");
    if((s.role!=4&&s.role!=5)||n!=-1||p!=1||d!=0)oracle_endpoint_unsupported("negative_binomial",n,p,d);
    s.active=true;s.threshold_seen=false;
    oracle_endpoint_context_log("negative_binomial_begin",",\"law_code\":3,\"n\":-1,\"p\":1,\"d\":0");
}
inline bool oracle_axillary_begin(float p) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return false;
    if(!s.axillary_scope)return false;
    if(s.mechanism!=2||(!std::isfinite(p)||p<=0||p>=1)||s.role!=6||s.lp!=1||s.slot<1||s.slot>s.size)
        oracle_endpoint_unsupported("axillary_bernoulli_out_of_scope",1,p,0);
    s.axillary_active=true;s.bernoulli_p=p;s.threshold_seen=false;
    char tail[180];std::snprintf(tail,sizeof(tail),",\"call_index\":%ld,\"law_code\":2,\"n\":1,\"p\":%.17g,\"d\":0",s.used+1,double(p));
    oracle_endpoint_context_log("axillary_begin",tail);return true;
}
inline bool oracle_endpoint_next(double &value) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return false;
    if(!s.active&&!s.axillary_active)oracle_endpoint_unsupported("unscoped_random",0,0,0);
    if(s.threshold_seen)oracle_endpoint_fail("extra_uniform_in_endpoint_law");
    if(s.used>=long(s.values.size())) {
        char pending[330];std::snprintf(pending,sizeof(pending),",\"requested_stage\":2,\"stop_kind\":\"uniform_budget\",\"profile_completed\":false,\"uniform_count\":%ld,\"capacity\":%ld,\"call_index\":%ld,\"law_code\":%d,\"n\":%d,\"p\":%.17g,\"d\":0,\"trial_index\":1",s.used,long(s.values.size()),s.used+1,s.axillary_active?2:3,s.axillary_active?1:-1,s.axillary_active?s.bernoulli_p:1.);
        oracle_endpoint_context_log("endpoint_terminal",pending);::_exit(89);
    }
    const double actual[16]={double(s.event),double(s.actor),s.time,double(s.gu),double(s.cycle),double(s.site),double(s.role),s.axillary_active?2.:3.,s.axillary_active?1.:-1.,s.axillary_active?s.bernoulli_p:1.,0,1,0,double(s.lp),double(s.slot),double(s.size)};
    if(s.replay)for(int i=0;i<16;++i)if(i!=12&&s.tape[s.used][i]!=actual[i])oracle_endpoint_fail("context_or_law_mismatch");
    value=s.values[s.used++];char tail[250];std::snprintf(tail,sizeof(tail),",\"draw_index\":%ld,\"call_index\":%ld,\"law_code\":%d,\"n\":%d,\"p\":%.17g,\"d\":0,\"trial_index\":1,\"value\":%.17g",s.used,s.used,s.axillary_active?2:3,s.axillary_active?1:-1,s.axillary_active?s.bernoulli_p:1.,value);
    oracle_endpoint_context_log(s.axillary_active?"axillary_draw":"residence_draw",tail);return true;
}
inline void oracle_axillary_end(float uniform,long result) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(!s.axillary_active||!s.axillary_scope)oracle_endpoint_fail("unbound_axillary_result");
    char tail[250];std::snprintf(tail,sizeof(tail),",\"call_index\":%ld,\"law_code\":2,\"n\":1,\"p\":%.17g,\"d\":0,\"trial_index\":1,\"result\":%ld,\"uniform_float\":%.17g,\"uniform_count\":1",s.used,s.bernoulli_p,result,double(uniform));
    oracle_endpoint_context_log("axillary_end",tail);s.axillary_active=false;
}
inline void oracle_endpoint_threshold(double value) {OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;if(!s.active||s.threshold_seen)oracle_endpoint_fail("invalid_threshold");s.threshold_seen=true;s.threshold=value;}
inline void oracle_endpoint_negative_end(float parameter,float p,long d,long result) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(!s.active||!s.threshold_seen||parameter!=1||p!=1||d!=0)oracle_endpoint_fail("invalid_negative_completion");
    char tail[240];std::snprintf(tail,sizeof(tail),",\"law_code\":3,\"n\":-1,\"p\":1,\"d\":0,\"result\":%ld,\"uniform_float\":%.17g,\"uniform_count\":1,\"cumulative_uniform_count\":%ld",result,s.threshold,s.used);
    oracle_endpoint_context_log("residence_end",tail);s.active=false;s.role=0;
}
inline void oracle_endpoint_constructor_complete(const void *axis,double current,double next,long stock,long tests,double interval) {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(s.active||!s.constructing.erase(axis))oracle_endpoint_fail("invalid_constructor_completion");
    oracle_write("constructor_complete",",\"event_index\":%ld,\"axis_id\":%ld,\"time\":%.17g,\"current_reference_age\":%.17g,\"next_reference_age\":%.17g,\"residence_stock\":%ld,\"test_budget\":%ld,\"test_interval\":%.17g",s.event,oracle_axis_id(axis),s.time,current,next,stock,tests,interval);
}
inline void oracle_endpoint_polycycle(const void *axis,long oldstate,long query,long result,long count) {
    const OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    oracle_write("polycycle_observation",",\"event_index\":%ld,\"axis_id\":%ld,\"time\":%.17g,\"query_reference_age\":%ld,\"old_state\":%ld,\"result\":%ld,\"cycle_count\":%ld",s.event,oracle_axis_id(axis),s.time,query,oldstate,result,count);
}
inline void oracle_endpoint_finish() {
    OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;
    if(s.active||s.axillary_scope||s.axillary_active||!s.constructing.empty())oracle_endpoint_fail("unfinished_scope");
    if(s.replay&&s.used!=long(s.values.size()))oracle_endpoint_fail("unused_tape_entries");
    oracle_write("endpoint_terminal",",\"stop_kind\":\"stage_complete\",\"profile_completed\":true,\"uniform_count\":%ld,\"event_count\":%ld,\"requested_stage\":2",s.used,s.event);
}
// Authored observer extension. Native cumulativeLaw arithmetic/loop are unchanged.
struct OracleCategorical {
    bool scope,active,seen,consumed,observed;
    long oldstate,input_oldstate,direction,position,zone,test_count; float probabilities[3],cdf[3];
    OracleCategorical():scope(false),active(false),seen(false),consumed(false),observed(false),oldstate(-1),input_oldstate(-1),direction(0),position(-1),zone(-1),test_count(-1){for(int i=0;i<3;++i)probabilities[i]=cdf[i]=0;}
};
inline OracleCategorical &oracle_categorical_state(){static OracleCategorical c;return c;}
inline void oracle_categorical_log(const char *kind,const char *tail){
 const OracleEndpoint &s=oracle_endpoint_state();const OracleCategorical &c=oracle_categorical_state();
 oracle_write(kind,",\"event_index\":%ld,\"axis_id\":%ld,\"time\":%.17g,\"gu_index_zero_based\":%ld,\"cycle_index_zero_based\":%ld,\"test_cursor_zero_based\":%ld,\"role_code\":7,\"law_code\":4,\"n\":3,\"p\":%.17g,\"d\":0,\"trial_index\":1,\"query_reference_age\":%.17g,\"current_reference_age\":%.17g,\"birth_time\":%.17g,\"lateral_production_index\":%ld,\"whorl_slot\":0,\"whorl_size\":0,\"mechanism_source_code\":0,\"bearer_reference_age\":%.17g,\"probability_0\":%.17g,\"probability_1\":%.17g,\"probability_2\":%.17g,\"categorical_old_state\":%ld,\"categorical_input_old_state\":%ld,\"categorical_callsite_code\":1,\"direction\":%ld,\"branching_position_zero_based\":%ld,\"zone_index_zero_based\":%ld,\"growth_unit_test_count\":%ld,\"probabilities\":[%.17g,%.17g,%.17g],\"cumulative_probabilities\":[%.17g,%.17g,%.17g]%s",s.event,s.actor,s.time,s.gu,s.cycle,s.site,double(c.probabilities[0]),s.query,s.current,s.birth,s.lp,s.bearer_age,double(c.probabilities[0]),double(c.probabilities[1]),double(c.probabilities[2]),c.oldstate,c.input_oldstate,c.direction,c.position,c.zone,c.test_count,double(c.probabilities[0]),double(c.probabilities[1]),double(c.probabilities[2]),double(c.cdf[0]),double(c.cdf[1]),double(c.cdf[2]),tail);
}
inline void oracle_categorical_context(const void *axis,double clock,double birth,double current,double query,long gu,long cycle,long site,long lp,long direction,long position,long oldstate,long input_oldstate,long zone,long test_count){
 OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;OracleCategorical &c=oracle_categorical_state();
 if(c.scope||c.active||s.active||s.axillary_scope||s.axillary_active)oracle_endpoint_fail("nested_categorical_scope");
 c=OracleCategorical();c.scope=true;c.oldstate=oldstate;c.input_oldstate=input_oldstate;c.direction=direction;c.position=position;c.zone=zone;c.test_count=test_count;
 s.actor=oracle_axis_id(axis);s.time=clock;s.birth=birth;s.current=current;s.query=query;s.bearer_age=query;s.gu=gu;s.cycle=cycle;s.site=site;s.role=7;s.lp=lp;s.slot=s.size=s.mechanism=0;
}
inline bool oracle_categorical_load(float *probabilities,float *cdf,long count){
 OracleEndpoint &s=oracle_endpoint_state();OracleCategorical &c=oracle_categorical_state();if(!s.enabled||!c.scope)return false;
 if(count!=3)oracle_endpoint_unsupported("categorical_state_count",count,probabilities[0],0);
 for(int i=0;i<3;++i){c.probabilities[i]=probabilities[i];c.cdf[i]=cdf[i];if(!std::isfinite(probabilities[i])||!std::isfinite(cdf[i]))oracle_endpoint_unsupported("nonfinite_cumulative_transition",count,probabilities[0],0);}
 return true;
}
inline bool oracle_categorical_begin(float *probabilities,float *cdf,long count){
 OracleEndpoint &s=oracle_endpoint_state();OracleCategorical &c=oracle_categorical_state();if(!oracle_categorical_load(probabilities,cdf,count))return false;
 if(s.lp!=1){char tail[250];std::snprintf(tail,sizeof(tail),",\"requested_stage\":2,\"stop_kind\":\"unsupported_random\",\"law\":\"categorical_callsite_out_of_scope\",\"profile_completed\":false,\"uniform_count\":%ld",s.used);oracle_categorical_log("endpoint_terminal",tail);::_exit(88);}
 if(c.active||c.observed)oracle_endpoint_fail("duplicate_categorical_begin");c.active=true;c.observed=true;c.seen=false;
 char tail[100];std::snprintf(tail,sizeof(tail),",\"call_index\":%ld",s.used+1);oracle_categorical_log("categorical_begin",tail);return true;
}
inline void oracle_categorical_shortcut(float *probabilities,float *cdf,long count,long result){
 OracleEndpoint &s=oracle_endpoint_state();OracleCategorical &c=oracle_categorical_state();if(!oracle_categorical_load(probabilities,cdf,count)||(s.lp<1||s.lp>2))return;
 c.observed=true;char tail[180];std::snprintf(tail,sizeof(tail),",\"call_index\":0,\"result\":%ld,\"result_zero_based\":%ld,\"uniform_count\":0",result,result);oracle_categorical_log("categorical_deterministic",tail);
}
inline bool oracle_categorical_or_endpoint_next(double &value){
 OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return false;OracleCategorical &c=oracle_categorical_state();
 if(!c.active){
  if(s.replay&&s.used<long(s.tape.size()))for(int i=16;i<20;++i)if(s.tape[s.used][i]!=(i==19?-1.:0.))oracle_endpoint_fail("noncategorical_extras_not_na");
  return oracle_endpoint_next(value);
 }
 if(c.seen)oracle_endpoint_fail("extra_uniform_in_categorical_law");
 if(s.used>=long(s.values.size())){char tail[240];std::snprintf(tail,sizeof(tail),",\"requested_stage\":2,\"stop_kind\":\"uniform_budget\",\"profile_completed\":false,\"uniform_count\":%ld,\"capacity\":%ld,\"call_index\":%ld",s.used,long(s.values.size()),s.used+1);oracle_categorical_log("endpoint_terminal",tail);::_exit(89);}
 const float u=float(s.values[s.used]);bool covered=false;for(int i=0;i<3;++i)if(c.cdf[i]>u){covered=true;break;}
 if(!covered){char tail[220];std::snprintf(tail,sizeof(tail),",\"requested_stage\":2,\"stop_kind\":\"unsupported_random\",\"law\":\"undefined_native_cumulative_index\",\"profile_completed\":false,\"uniform_count\":%ld",s.used);oracle_categorical_log("endpoint_terminal",tail);::_exit(88);}
 const double actual[20]={double(s.event),double(s.actor),s.time,double(s.gu),double(s.cycle),double(s.site),7,4,3,double(c.probabilities[0]),0,1,0,double(s.lp),0,0,double(c.probabilities[0]),double(c.probabilities[1]),double(c.probabilities[2]),double(c.oldstate)};
 if(s.replay)for(int i=0;i<20;++i)if(i!=12&&s.tape[s.used][i]!=actual[i])oracle_endpoint_fail("categorical_context_or_vector_mismatch");
 value=s.values[s.used++];c.seen=c.consumed=true;char tail[200];std::snprintf(tail,sizeof(tail),",\"draw_index\":%ld,\"call_index\":%ld,\"value\":%.17g",s.used,s.used,value);oracle_categorical_log("categorical_draw",tail);return true;
}
inline void oracle_categorical_end(float uniform,long result){
 OracleEndpoint &s=oracle_endpoint_state();OracleCategorical &c=oracle_categorical_state();if(!s.enabled||!c.active)return;
 if(!c.seen||result<0||result>=3)oracle_endpoint_fail("invalid_categorical_completion");
 char tail[240];std::snprintf(tail,sizeof(tail),",\"call_index\":%ld,\"result\":%ld,\"result_zero_based\":%ld,\"uniform_float\":%.17g,\"uniform_count\":1",s.used,result,result,double(uniform));oracle_categorical_log("categorical_end",tail);c.active=false;
}
inline long oracle_categorical_family(long value){
 if(value==0||value==8||value==9||value==10)return 1;
 if(value==1||value==2||value==4||value==6)return 2;
 if(value==3)return 3;
 if(value==255)return 0;
 return -1;
}
inline long oracle_categorical_previous_family(long state){
 const long family=oracle_categorical_family(state);
 return family==1?0:(family==2?2:(family==3?3:255));
}
inline void oracle_categorical_semantic(long state){
 OracleEndpoint &s=oracle_endpoint_state();OracleCategorical &c=oracle_categorical_state();if(!s.enabled||!c.scope)return;
 if(c.active)oracle_endpoint_fail("unfinished_categorical_law");
 if(c.observed){char tail[260];std::snprintf(tail,sizeof(tail),",\"call_index\":%ld,\"uniform_count\":%d,\"semantic_source_state\":%ld,\"semantic_result_one_based\":%ld,\"categorical_previous_family\":%ld",c.consumed?s.used:0,c.consumed?1:0,state,oracle_categorical_family(state),oracle_categorical_previous_family(c.oldstate));oracle_categorical_log("categorical_semantic",tail);}
 c.scope=false;s.role=0;s.lp=s.slot=s.size=s.mechanism=0;
}

// Authored observation only: actual CycleAMAP::init endpoint preformation.
// This frame is separate from OracleEndpoint: observing a zero-U call must not
// overwrite the last historical draw's context or any engine state.
struct OracleMerisierPreformation {
 bool scope,entered,finished; const void *axis; long event,gu,cycle,site,init_cycle,max_tests,two_zone,tests_before,d,rounded;
 double clock,birth,current,query; float n,p;
 OracleMerisierPreformation():scope(false),entered(false),finished(false),axis(NULL),event(0),gu(-1),cycle(-1),site(-1),init_cycle(0),max_tests(0),two_zone(0),tests_before(0),d(0),rounded(0),clock(0),birth(0),current(0),query(0),n(0),p(0){}
};
inline OracleMerisierPreformation &oracle_merisier_preformation(){static OracleMerisierPreformation frame;return frame;}
inline void oracle_merisier_preform_context(const void *axis,double clock,double birth,double current,double query,long gu,long cycle,long site,long init_cycle,long max_tests,long two_zone,long tests_before,float n,float p,long d){
 OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;OracleMerisierPreformation &b=oracle_merisier_preformation();
 if(b.scope||s.active||s.axillary_active||oracle_categorical_state().active)oracle_endpoint_fail("nested_merisier_preformation");
 b=OracleMerisierPreformation();b.scope=true;b.axis=axis;b.event=s.event;b.clock=clock;b.birth=birth;b.current=current;b.query=query;b.gu=gu;b.cycle=cycle;b.site=site;b.init_cycle=init_cycle;b.max_tests=max_tests;b.two_zone=two_zone;b.tests_before=tests_before;b.n=n;b.p=p;b.d=d;
 if(!std::isfinite(n)||!std::isfinite(p)||n<0||p<0||p>1)oracle_endpoint_fail("unreviewed_merisier_preformation_parameters");
}
inline void oracle_merisier_preform_begin(float requested_n,float rounded_n,float p,long d){
 const OracleEndpoint &s=oracle_endpoint_state();OracleMerisierPreformation &b=oracle_merisier_preformation();if(!s.enabled||!b.scope)return;
 if(b.entered||requested_n!=b.n||p!=b.p||d!=b.d)oracle_endpoint_fail("merisier_preformation_parameter_binding");
 b.entered=true;b.rounded=long(rounded_n);
 if(rounded_n>0&&p>0&&p<1)oracle_endpoint_fail("unreviewed_merisier_preformation_draw");
}
inline void oracle_merisier_preform_end(long rounded_n,long successes,long result){
 const OracleEndpoint &s=oracle_endpoint_state();OracleMerisierPreformation &b=oracle_merisier_preformation();if(!s.enabled||!b.scope)return;
 const long wanted=b.p==1?rounded_n:0;
 if(!b.entered||b.finished||rounded_n!=b.rounded||successes!=wanted||result!=successes+b.d)oracle_endpoint_fail("merisier_preformation_endpoint_result");
 b.finished=true;
 oracle_write("preformation_binomial_deterministic",",\"event_index\":%ld,\"axis_id\":%ld,\"time\":%.17g,\"gu_index_zero_based\":%ld,\"cycle_index_zero_based\":%ld,\"test_cursor_zero_based\":%ld,\"role_code\":8,\"law_code\":1,\"n\":%.17g,\"p\":%.17g,\"d\":%ld,\"trial_index\":1,\"query_reference_age\":%.17g,\"current_reference_age\":%.17g,\"birth_time\":%.17g,\"lateral_production_index\":0,\"whorl_slot\":0,\"whorl_size\":0,\"mechanism_source_code\":0,\"bearer_reference_age\":-1,\"probability_0\":0,\"probability_1\":0,\"probability_2\":0,\"categorical_old_state\":-1,\"rounded_n\":%ld,\"preformation_callsite_code\":1,\"initialization_cycle_index_zero_based\":%ld,\"preformation_max_test_count\":%ld,\"preformation_two_zone\":%ld,\"growth_unit_test_count_before\":%ld,\"call_index\":0,\"result_before_shift\":%ld,\"result\":%ld,\"uniform_count\":0",b.event,oracle_axis_id(b.axis),b.clock,b.gu,b.cycle,b.site,double(b.n),double(b.p),b.d,b.query,b.current,b.birth,b.rounded,b.init_cycle,b.max_tests,b.two_zone,b.tests_before,successes,result);
}
inline void oracle_merisier_preform_clear(){
 OracleMerisierPreformation &b=oracle_merisier_preformation();if(!oracle_endpoint_state().enabled)return;
 if(!b.scope||!b.finished)oracle_endpoint_fail("unfinished_merisier_preformation");b.scope=false;
}

#endif
