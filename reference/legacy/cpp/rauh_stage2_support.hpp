// Authored bounded observer: actual CycleAMAP::init positive binodec only.
struct OracleRauhPreformation {
 bool scope,active,seen,trial_finished;float n,p;long d,rounded_n,trial,result;double uniform;
 long init_cycle,max_tests,two_zone,tests_before;
 OracleRauhPreformation():scope(false),active(false),seen(false),trial_finished(false),n(0),p(0),d(0),rounded_n(0),trial(0),result(0),uniform(0),init_cycle(0),max_tests(0),two_zone(0),tests_before(0){}
};
inline OracleRauhPreformation &oracle_rauh_state(){static OracleRauhPreformation b;return b;}
inline void oracle_rauh_log(const char *kind,const char *tail){
 const OracleEndpoint &s=oracle_endpoint_state();const OracleRauhPreformation &b=oracle_rauh_state();
 oracle_write(kind,",\"event_index\":%ld,\"axis_id\":%ld,\"time\":%.17g,\"gu_index_zero_based\":%ld,\"cycle_index_zero_based\":%ld,\"test_cursor_zero_based\":%ld,\"role_code\":8,\"law_code\":1,\"n\":%.17g,\"p\":%.17g,\"d\":%ld,\"trial_index\":1,\"query_reference_age\":%.17g,\"current_reference_age\":%.17g,\"birth_time\":%.17g,\"lateral_production_index\":0,\"whorl_slot\":0,\"whorl_size\":0,\"mechanism_source_code\":0,\"bearer_reference_age\":-1,\"probability_0\":0,\"probability_1\":0,\"probability_2\":0,\"categorical_old_state\":-1,\"rounded_n\":%ld,\"preformation_callsite_code\":1,\"initialization_cycle_index_zero_based\":%ld,\"preformation_max_test_count\":%ld,\"preformation_two_zone\":%ld,\"growth_unit_test_count_before\":%ld%s",s.event,s.actor,s.time,s.gu,s.cycle,s.site,double(b.n),double(b.p),b.d,s.query,s.current,s.birth,b.rounded_n,b.init_cycle,b.max_tests,b.two_zone,b.tests_before,tail);
}
inline void oracle_rauh_stop(const char *law){
 const OracleEndpoint &s=oracle_endpoint_state();char tail[260];std::snprintf(tail,sizeof(tail),",\"requested_stage\":2,\"stop_kind\":\"unsupported_random\",\"law\":\"%s\",\"uniform_count\":%ld,\"profile_completed\":false",law,s.used);oracle_rauh_log("endpoint_terminal",tail);::_exit(88);
}
inline void oracle_rauh_context(const void *axis,double clock,double birth,double current,double query,long gu,long cycle,long site,long init_cycle,long max_tests,long two_zone,long tests_before){
 OracleEndpoint &s=oracle_endpoint_state();if(!s.enabled)return;OracleRauhPreformation &b=oracle_rauh_state();
 if(b.scope||b.active||s.active||s.axillary_active)oracle_endpoint_fail("nested_rauh_preformation");
 b=OracleRauhPreformation();b.scope=true;b.init_cycle=init_cycle;b.max_tests=max_tests;b.two_zone=two_zone;b.tests_before=tests_before;
 s.actor=oracle_axis_id(axis);s.time=clock;s.birth=birth;s.current=current;s.query=query;s.gu=gu;s.cycle=cycle;s.site=site;s.role=8;s.lp=s.slot=s.size=s.mechanism=0;s.bearer_age=-1;
}
inline void oracle_rauh_binomial_begin(float requested_n,float rounded_n,float p,long d){
 OracleEndpoint &s=oracle_endpoint_state();OracleRauhPreformation &b=oracle_rauh_state();if(!s.enabled||!b.scope)return;
 b.n=requested_n;b.rounded_n=long(rounded_n);b.p=p;b.d=d;
 if(!std::isfinite(requested_n)||!std::isfinite(p)||requested_n<0)oracle_rauh_stop("invalid_preformation_binomial");
 // Native endpoint loops remain unchanged and are observed only after their
 // true result. They add no row to the consumed-uniform stream.
 if(p<=0||p>=1||rounded_n==0)return;
 if(rounded_n!=1)oracle_rauh_stop("preformation_binomial_trial_count");
 if(d<0||d>b.max_tests)oracle_rauh_stop("preformation_binomial_shift");
 b.active=true;char tail[90];std::snprintf(tail,sizeof(tail),",\"call_index\":%ld",s.used+1);oracle_rauh_log("preformation_binomial_begin",tail);
}
inline void oracle_rauh_trial(long trial){OracleRauhPreformation &b=oracle_rauh_state();if(b.active){if(trial!=1||b.trial!=0)oracle_endpoint_fail("unexpected_rauh_trial");b.trial=trial;}}
inline bool oracle_rauh_bernoulli_begin(float p){
 const OracleRauhPreformation &b=oracle_rauh_state();if(!b.active)return false;
 if(!b.scope||b.trial!=1||p!=b.p||b.rounded_n!=1)oracle_endpoint_fail("rauh_binomial_trial_context");return true;
}
inline bool oracle_rauh_or_previous_next(double &value){
 OracleEndpoint &s=oracle_endpoint_state();OracleRauhPreformation &b=oracle_rauh_state();if(!s.enabled)return false;
 if(!b.active)return oracle_categorical_or_endpoint_next(value);
 if(b.seen||b.trial!=1)oracle_endpoint_fail("extra_uniform_in_rauh_binomial");
 if(s.used>=long(s.values.size())){char tail[220];std::snprintf(tail,sizeof(tail),",\"requested_stage\":2,\"stop_kind\":\"uniform_budget\",\"profile_completed\":false,\"uniform_count\":%ld,\"capacity\":%ld,\"call_index\":%ld",s.used,long(s.values.size()),s.used+1);oracle_rauh_log("endpoint_terminal",tail);::_exit(89);}
 const double actual[20]={double(s.event),double(s.actor),s.time,double(s.gu),double(s.cycle),double(s.site),8,1,double(b.n),double(b.p),double(b.d),1,0,0,0,0,0,0,0,-1};
 if(s.replay)for(int i=0;i<20;++i)if(i!=12&&s.tape[s.used][i]!=actual[i])oracle_endpoint_fail("rauh_context_or_binomial_parameter_mismatch");
 value=s.values[s.used++];b.seen=true;char tail[160];std::snprintf(tail,sizeof(tail),",\"draw_index\":%ld,\"call_index\":%ld,\"value\":%.17g",s.used,s.used,value);oracle_rauh_log("preformation_binomial_draw",tail);return true;
}
inline void oracle_rauh_or_axillary_end(float uniform,long result){
 OracleEndpoint &s=oracle_endpoint_state();OracleRauhPreformation &b=oracle_rauh_state();if(!s.enabled)return;
 if(!b.active){oracle_axillary_end(uniform,result);return;}
 if(!b.seen||b.trial_finished)oracle_endpoint_fail("unbound_rauh_trial_result");b.result=result;b.uniform=uniform;b.trial_finished=true;
 char tail[240];std::snprintf(tail,sizeof(tail),",\"call_index\":%ld,\"result\":%ld,\"trial_result\":%ld,\"uniform_float\":%.17g,\"uniform_count\":1",s.used,result,result,double(uniform));oracle_rauh_log("preformation_binomial_trial_end",tail);
}
inline void oracle_rauh_binomial_end(long rounded_n,long successes,long result){
 OracleEndpoint &s=oracle_endpoint_state();OracleRauhPreformation &b=oracle_rauh_state();if(!s.enabled||!b.scope)return;
 b.rounded_n=rounded_n;
 if(b.active){
  if(!b.seen||!b.trial_finished||successes!=b.result||result!=successes+b.d)oracle_endpoint_fail("rauh_aggregate_result_binding");
  char tail[300];std::snprintf(tail,sizeof(tail),",\"call_index\":%ld,\"result_before_shift\":%ld,\"trial_result\":%ld,\"result\":%ld,\"uniform_float\":%.17g,\"uniform_count\":1",s.used,successes,b.result,result,b.uniform);oracle_rauh_log("preformation_binomial_end",tail);b.active=false;
 }else{char tail[240];std::snprintf(tail,sizeof(tail),",\"call_index\":0,\"result_before_shift\":%ld,\"result\":%ld,\"uniform_count\":0",successes,result);oracle_rauh_log("preformation_binomial_deterministic",tail);}
}
inline void oracle_rauh_clear(){OracleRauhPreformation &b=oracle_rauh_state();if(b.active)oracle_endpoint_fail("unfinished_rauh_preformation");b.scope=false;oracle_endpoint_state().role=0;}
inline void oracle_rauh_stop_categorical(float *p,float *cdf,long n){
 OracleEndpoint &s=oracle_endpoint_state();if(oracle_categorical_load(p,cdf,n)){char tail[240];std::snprintf(tail,sizeof(tail),",\"requested_stage\":2,\"stop_kind\":\"unsupported_random\",\"law\":\"unreviewed_rauh_cumulative_transition\",\"uniform_count\":%ld,\"profile_completed\":false",s.used);oracle_categorical_log("endpoint_terminal",tail);::_exit(88);}
 oracle_endpoint_unsupported("categorical",n,cdf[0],0);
}
