// Observer-only supplement: native geometry equations and stream management run unchanged.
#include "Plant.h"
#include "PlantAMAP.h"
#include "BrancAMAP.h"
#include "GeomBranc.h"
#include "GeomElemCone.h"
#include "GeomManager.h"
#include "randomMers.h"
#include "geometry_profiles_observer.hpp"
void oracle_geometry_capture(Plant *plant) {
    OracleGeometryProfileState &s=oracle_geometry_profile_state();
    OracleEndpoint &architecture=oracle_endpoint_state();
    if(s.active||s.draws!=0) { std::fprintf(stderr,"duplicate geometry capture\n");::_exit(87); }
    const bool old_enabled=architecture.enabled;
    const int old_stream=plant->getConfigData().getRandomGenerator()->getCurrentIdx();
    const int old_counter=plant->getConfigData().getRandomGenerator()->getCounter();
    architecture.enabled=false;s.active=true;
    oracle_write("geometry_begin",",\"stream_before\":%d,\"counter_before\":%d",old_stream,old_counter);
    plant->computeGeometry(true);
    const std::vector<GeomBranc *> &axes=plant->getGeometry().getGeomBrancStack();
    long cone_count=0;
    for(std::size_t ai=0;ai<axes.size();++ai) {
        const long actor=oracle_geometry_existing_axis(axes[ai]->getBranc());
        if(actor<=0) { std::fprintf(stderr,"geometry owner absent from architectural observer\n");::_exit(87); }
        const std::vector<GeomElem *> &elements=axes[ai]->getElementsGeo();
        for(std::size_t ei=0;ei<elements.size();++ei) {
            GeomElemCone *element=dynamic_cast<GeomElemCone *>(elements[ei]);
            if(!element)continue;
            const Vector3 base=element->getMatrix().getTranslation();
            const Vector3 main=element->getMatrix().getMainVector();
            const Vector3 secondary=element->getMatrix().getSecondaryVector();
            const Vector3 normal=element->getMatrix().getNormalVector();
            Vector3 tip=main;tip*=static_cast<float>(element->getLength());tip+=base;
            ++cone_count;
            oracle_write("geometry_organ",",\"axis_id\":%ld,\"axis_internode_index_zero_based\":%d,\"base\":[%.17g,%.17g,%.17g],\"tip\":[%.17g,%.17g,%.17g],\"frame_main\":[%.17g,%.17g,%.17g],\"frame_secondary\":[%.17g,%.17g,%.17g],\"frame_normal\":[%.17g,%.17g,%.17g],\"length\":%.17g,\"diameter_bottom\":%.17g,\"diameter_top\":%.17g",actor,element->getPosInBranc(),double(base.x()),double(base.y()),double(base.z()),double(tip.x()),double(tip.y()),double(tip.z()),double(main.x()),double(main.y()),double(main.z()),double(secondary.x()),double(secondary.y()),double(secondary.z()),double(normal.x()),double(normal.y()),double(normal.z()),element->getLength(),double(element->getBottomDiam()),double(element->getTopDiam()));
        }
    }
    const int final_stream=plant->getConfigData().getRandomGenerator()->getCurrentIdx();
    const int final_counter=plant->getConfigData().getRandomGenerator()->getCounter();
    oracle_write("geometry_complete",",\"axis_count\":%ld,\"organ_count\":%ld,\"uniform_count\":%ld,\"alea_call_count\":%ld,\"stream_after\":%d,\"counter_after\":%d",long(axes.size()),cone_count,s.draws,s.alea_calls,final_stream,final_counter);
    s.active=false;architecture.enabled=old_enabled;
}
