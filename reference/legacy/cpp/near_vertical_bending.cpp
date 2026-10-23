#include <cstdio>
#include <cmath>
#include "Vector.h"
#include "Matrix.h"
#include "UtilMath.h"
// The source operation sequence from GeomBrancAMAP::determine_plagio and
// axeInsertionOn is reproduced here using the original native vector/matrix
// implementations. This tiny executable has no RNG or plant simulation.
void level(Matrix4 &m, const Vector3 main, const Vector3 target=Vector3(0,0,1)) {
    Vector3 secondary=projection_plan(main,target);secondary.normalize();
    const Vector3 normal=Vector3::axisRotation(main,secondary,(float)GEOM_HALF_PI);
    m.setMainVector(main.x(),main.y(),main.z());
    m.setSecondaryVector(secondary.x(),secondary.y(),secondary.z());
    m.setNormalVector(normal.x(),normal.y(),normal.z());
}
void guard(Matrix4 &reference) {
    if(std::fabs(reference(0,2))<.0001 && std::fabs(reference(1,2))<.0001)
        reference(0,2)=(float).0001;
}
void vector(const Vector3 &v) { std::printf("[%.17g,%.17g,%.17g]",double(v.x()),double(v.y()),double(v.z())); }
void frame(const char *name, Matrix4 &m) {
    std::printf("{\"name\":\"%s\",\"main\":",name);vector(m.getMainVector());
    std::printf(",\"secondary\":");vector(m.getSecondaryVector());
    std::printf(",\"normal\":");vector(m.getNormalVector());std::puts("}");
}
void bend(const char *name,Matrix4 m,float angle) {
    guard(m); Matrix4 tmp;level(tmp,m.getMainVector(),Vector3(0,0,100));
    m=Matrix4::axisRotation(tmp.getNormalVector(),angle)*m;
    level(m,m.getMainVector());frame(name,m);
}
void insert(const char *name,Matrix4 m,float insertion,float phyllotaxy) {
    Matrix4 reference=m;guard(reference);
    m=Matrix4::axisRotation(reference.getMainVector(),phyllotaxy)*
      Matrix4::axisRotation(reference.getNormalVector(),-insertion)*m;
    frame(name,m);
}
int main() {
    Matrix4 vertical;
    bend("aliased_bending_vertical_angle_zero",vertical,0.0f);
    bend("aliased_bending_vertical_angle_point1",vertical,0.1f);
    Matrix4 near=Matrix4::axisRotation(Vector3(0,0,1),0.7f);
    near.setMainVector(-6e-7f,1e-8f,1.0f);
    bend("aliased_bending_nearvertical_angle_zero",near,0.0f);
    insert("separate_reference_mode1_vertical_zero_insertion_phi_point4",vertical,0.0f,0.4f);
    insert("separate_reference_mode1_vertical_point5_insertion_phi_point4",vertical,0.5f,0.4f);
    Matrix4 tinytilt=Matrix4::axisRotation(Vector3(0,1,0),0.001f);
    bend("aliased_bending_tinytilt_angle_zero",tinytilt,0.0f);
    bend("aliased_bending_tinytilt_angle_point01",tinytilt,0.01f);
    Matrix4 tilted;level(tilted,Vector3(0.06f,0.0f,std::sqrt(1.0f-0.06f*0.06f)));
    bend("aliased_bending_toward_vertical",tilted,std::asin(0.06f));
}
