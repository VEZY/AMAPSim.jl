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
