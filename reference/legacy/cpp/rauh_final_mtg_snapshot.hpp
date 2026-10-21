#ifndef AMAPSIM_RAUH_FINAL_MTG_SNAPSHOT_HPP
#define AMAPSIM_RAUH_FINAL_MTG_SNAPSHOT_HPP
// Authored post-simulation observer. Ss() returns a copy of child pointers;
// no native positioning cursor, scheduling state or stochastic call is changed.
#include "BrancAMAP.h"
#include "CycleAMAP.h"
#include "InterNodeAMAP.h"
#include "PlantAMAP.h"
#include "Topology.h"
#include "defAMAP.h"

inline long oracle_final_mtg_count(DecompAxeLevel *node,int level){
    if(node->getLevel()==level)return 1;
    long count=0;const std::vector<DecompAxeLevel *> children=node->Ss();
    for(std::size_t i=0;i<children.size();++i)count+=oracle_final_mtg_count(children[i],level);
    return count;
}
inline void oracle_final_mtg_level(DecompAxeLevel *node,int expected){
    if(!node||node->getLevel()!=expected)oracle_endpoint_fail("unexpected_final_mtg_decomposition_level");
}
inline void oracle_final_mtg_snapshot(Plant *plant){
    long total_gu=0,total_cycle=0,total_zone=0,total_test=0,total_internode=0,axis_count=0;
    if(plant->getTopology().nbBranc>0 && plant->getTopology().getTrunc()!=NULL){
        for(Branc *raw=plant->getTopology().seekTree(TopoManager::RESET);raw;raw=plant->getTopology().seekTree(TopoManager::NEXT)){
            BrancAMAP *axis=static_cast<BrancAMAP *>(raw);const long actor=oracle_axis_id(axis);++axis_count;
            const std::vector<DecompAxeLevel *> gus=axis->Ss();long axis_test=0,axis_internode=0;
            for(std::size_t g=0;g<gus.size();++g){
                oracle_final_mtg_level(gus[g],GROWTHUNIT);GrowthUnitAMAP *gu=static_cast<GrowthUnitAMAP *>(gus[g]);++total_gu;
                const std::vector<DecompAxeLevel *> cycles=gu->Ss();long gu_test=0;
                oracle_write("final_mtg_growth_unit",",\"axis_id\":%ld,\"gu_index_zero_based\":%ld,\"physiological_age\":%.17g,\"test_interval\":%.17g,\"cycle_count\":%ld,\"zone_count\":%ld,\"test_count\":%ld,\"internode_count\":%ld",actor,long(g),gu->phyAgeGu,gu->timeForATest,long(cycles.size()),oracle_final_mtg_count(gu,ZONE),oracle_final_mtg_count(gu,TESTUNIT),oracle_final_mtg_count(gu,INTERNODE));
                for(std::size_t c=0;c<cycles.size();++c){
                    oracle_final_mtg_level(cycles[c],GROWTHCYCLE);CycleAMAP *cycle=static_cast<CycleAMAP *>(cycles[c]);++total_cycle;
                    const std::vector<DecompAxeLevel *> zones=cycle->Ss();long cycle_test=0;
                    oracle_write("final_mtg_cycle",",\"axis_id\":%ld,\"gu_index_zero_based\":%ld,\"cycle_index_zero_based\":%ld,\"zone_count\":%ld,\"test_count\":%ld,\"internode_count\":%ld,\"intrinsic_ended\":%d",actor,long(g),long(c),long(zones.size()),oracle_final_mtg_count(cycle,TESTUNIT),oracle_final_mtg_count(cycle,INTERNODE),int(cycle->end));
                    for(std::size_t z=0;z<zones.size();++z){
                        oracle_final_mtg_level(zones[z],ZONE);++total_zone;const std::vector<DecompAxeLevel *> tests=zones[z]->Ss();
                        oracle_write("final_mtg_zone",",\"axis_id\":%ld,\"gu_index_zero_based\":%ld,\"cycle_index_zero_based\":%ld,\"zone_index_zero_based\":%ld,\"test_count\":%ld,\"internode_count\":%ld",actor,long(g),long(c),long(z),long(tests.size()),oracle_final_mtg_count(zones[z],INTERNODE));
                        for(std::size_t t=0;t<tests.size();++t,++cycle_test,++gu_test,++axis_test){
                            oracle_final_mtg_level(tests[t],TESTUNIT);++total_test;const std::vector<DecompAxeLevel *> internodes=tests[t]->Ss();
                            if(internodes.size()>1)oracle_endpoint_fail("multiple_internodes_in_final_test");
                            oracle_write("final_mtg_test",",\"axis_id\":%ld,\"gu_index_zero_based\":%ld,\"cycle_index_zero_based\":%ld,\"zone_index_zero_based\":%ld,\"test_index_within_zone_zero_based\":%ld,\"test_index_within_cycle_zero_based\":%ld,\"test_index_within_gu_zero_based\":%ld,\"test_index_within_axis_zero_based\":%ld,\"internode_count\":%ld",actor,long(g),long(c),long(z),long(t),cycle_test,gu_test,axis_test,long(internodes.size()));
                            for(std::size_t e=0;e<internodes.size();++e,++axis_internode){
                                oracle_final_mtg_level(internodes[e],INTERNODE);++total_internode;InterNodeAMAP *node=static_cast<InterNodeAMAP *>(internodes[e]);
                                oracle_write("final_mtg_internode",",\"axis_id\":%ld,\"gu_index_zero_based\":%ld,\"cycle_index_zero_based\":%ld,\"zone_index_zero_based\":%ld,\"test_index_within_zone_zero_based\":%ld,\"test_index_within_cycle_zero_based\":%ld,\"test_index_within_gu_zero_based\":%ld,\"test_index_within_axis_zero_based\":%ld,\"internode_index_within_axis_zero_based\":%ld,\"birth_time\":%.17g,\"physiological_age_inherited_from_growth_unit\":%.17g",actor,long(g),long(c),long(z),long(t),cycle_test,gu_test,axis_test,axis_internode,node->instant,gu->phyAgeGu);
                            }
                        }
                    }
                }
            }
        }
    }
    oracle_write("final_mtg_complete",",\"axis_count\":%ld,\"growth_unit_count\":%ld,\"cycle_count\":%ld,\"zone_count\":%ld,\"test_count\":%ld,\"internode_count\":%ld,\"horizon\":%.17g",axis_count,total_gu,total_cycle,total_zone,total_test,total_internode,Scheduler::instance()->getHotStop());
}
#endif
