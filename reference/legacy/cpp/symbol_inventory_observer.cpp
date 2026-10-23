// Extend the pinned observer after its unmodified geometry capture.
#define oracle_geometry_capture original_geometry_capture
#include "prior_geometry_profiles_observer.cpp"
#undef oracle_geometry_capture
#include <typeinfo>
void oracle_geometry_capture(Plant *plant) {
    original_geometry_capture(plant);
    long total=0,cones=0;
    const std::vector<GeomBranc *> &axes=plant->getGeometry().getGeomBrancStack();
    for(std::size_t ai=0;ai<axes.size();++ai) {
        const long actor=oracle_geometry_existing_axis(axes[ai]->getBranc());
        const std::vector<GeomElem *> &elements=axes[ai]->getElementsGeo();
        for(std::size_t ei=0;ei<elements.size();++ei) {
            GeomElem *element=elements[ei];
            GeomElemCone *cone=dynamic_cast<GeomElemCone *>(element);
            ++total; if(cone)++cones;
            oracle_write("geometry_symbol_owner",",\"axis_id\":%ld,\"axis_internode_index_zero_based\":%d,\"carrier_cpp_type\":\"%s\",\"is_cone_carrier\":%s,\"symbol_id\":%d",
                actor,element->getPosInBranc(),typeid(*element).name(),cone?"true":"false",cone?cone->getSymbole():-1);
        }
    }
    Vector3 position=plant->getGeometry().getPosition();
    oracle_write("geometry_symbol_inventory_complete",",\"all_carrier_count\":%ld,\"cone_carrier_count\":%ld,\"other_carrier_count\":%ld,\"plant_geometry_position\":[%.17g,%.17g,%.17g]",total,cones,total-cones,double(position.x()),double(position.y()),double(position.z()));
}
