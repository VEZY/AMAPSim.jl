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
 OracleEndpoint &s=oracle_endpoint_state();OracleCategorical &c=oracle_categorical_state();if(!oracle_categorical_load(probabilities,cdf,count)||s.lp!=1)return;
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
