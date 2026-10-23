#include <cstdio>
#include <cmath>
#include "Vector.h"
#include "Matrix.h"
#include "UtilMath.h"

// Source-level equations from GeomBrancAMAP::axeInsertionOn (modes 1/6/8),
// determine_plagio and GeomBrancCone::computeInsertTranslation. Arithmetic uses
// the original native Vector3/Matrix4/projection implementations. No RNG calls.
void vector(const Vector3 &v) {
    std::printf("[%.17g,%.17g,%.17g]",double(v.x()),double(v.y()),double(v.z()));
}
void columns(const Matrix4 &m) {
    std::printf("\"main\":"); vector(m.getMainVector());
    std::printf(",\"secondary\":"); vector(m.getSecondaryVector());
    std::printf(",\"normal\":"); vector(m.getNormalVector());
}
void level(Matrix4 &m, Vector3 main, Vector3 target=Vector3(0,0,1)) {
    Vector3 secondary=projection_plan(main,target); secondary.normalize();
    const Vector3 normal=Vector3::axisRotation(main,secondary,FGEOM_HALF_PI);
    m.setMainVector(main.x(),main.y(),main.z());
    m.setSecondaryVector(secondary.x(),secondary.y(),secondary.z());
    m.setNormalVector(normal.x(),normal.y(),normal.z());
}
void guard(Matrix4 &reference) {
    if(std::fabs(reference(0,2))<.0001 && std::fabs(reference(1,2))<.0001)
        reference(0,2)=(float).0001;
}
float wrap(float angle) {
    const long i=(long)(angle/FGEOM_TWO_PI);
    return i ? angle-FGEOM_TWO_PI*i : angle;
}
Matrix4 primary(int mode,float nominal,float ratio,double draw,float &ins,float &phy) {
    Matrix4 current,reference; guard(reference);
    const double randi=0.5-draw,randp=0.5-draw;
    ins=wrap(nominal)*(1.0f+ratio*(float)randi);
    phy=FGEOM_PI*ratio*(float)randp; // primary nominal phyllotaxy is zero
    current=Matrix4::axisRotation(reference.getMainVector(),phy)*
        Matrix4::axisRotation(reference.getNormalVector(),-ins)*current;
    if(mode==6) level(current,current.getMainVector());
    return current;
}
void primary_row(const char *name,int mode,float nominal,float ratio,double draw) {
    float ins,phy; Matrix4 result=primary(mode,nominal,ratio,draw,ins,phy);
    std::printf("{\"kind\":\"primary\",\"name\":\"%s\",\"insertion_type\":%d,"
        "\"nominal_insertion\":%.17g,\"nominal_phyllotaxy\":0,"
        "\"random_ratio\":%.17g,\"effective_draw\":%.17g,"
        "\"realized_insertion\":%.17g,\"realized_phyllotaxy\":%.17g,",
        name,mode,double(nominal),double(ratio),draw,double(ins),double(phy));
    columns(result); std::puts("}");
}
Matrix4 bend(Matrix4 current,float angle) {
    guard(current); Matrix4 temporary;
    level(temporary,current.getMainVector(),Vector3(0,0,100));
    current=Matrix4::axisRotation(temporary.getNormalVector(),wrap(angle))*current;
    level(current,current.getMainVector()); return current;
}
void radial_row(const char *name,int mode,float nominal,Vector3 bearer,Vector3 child,
        float diameter=2.0f,float length=5.0f,Vector3 base=Vector3(1,2,3)) {
    Vector3 offset,projected=projection_mat(bearer,child);
    const bool radial=(mode!=1 && nominal!=0);
    if(radial) { offset=projected; offset.normalize(); offset*=diameter*0.4f; }
    const Matrix4 center=Matrix4::translation(bearer*length);
    const Matrix4 initial=Matrix4::translation(base);
    const Vector3 tip=(center*initial).getTranslation();
    const Vector3 attached=(Matrix4::translation(offset)*center*initial).getTranslation();
    std::printf("{\"kind\":\"radial\",\"name\":\"%s\",\"insertion_type\":%d,"
        "\"nominal_insertion\":%.17g,\"bearer_top_diameter\":%.17g,"
        "\"bearer_length\":%.17g,\"child_main_stage\":\"after_computeBending\","
        "\"radial_gate\":%s,\"bearer_base\":",name,mode,double(nominal),
        double(diameter),double(length),radial?"true":"false"); vector(base);
    std::printf(",\"bearer_main\":"); vector(bearer);
    std::printf(",\"child_main\":"); vector(child);
    std::printf(",\"raw_projection\":"); vector(projected);
    std::printf(",\"offset\":"); vector(offset);
    std::printf(",\"bearer_tip\":"); vector(tip);
    std::printf(",\"child_base\":"); vector(attached); std::puts("}");
}
int main() {
    primary_row("primary_mode1_oblique",1,0.3f,0.4f,0.25);
    primary_row("primary_mode6_oblique",6,0.3f,0.4f,0.25);
    const Matrix4 bearer=Matrix4::axisRotation(Vector3(1,0,0),0.4f)*
        Matrix4::axisRotation(Vector3(0,1,0),0.3f);
    // An ordinary native mode-8 operation supplies the post-bending child main.
    const Matrix4 child=bend(Matrix4::axisRotation(Vector3(0,1,0),0.5f),0.07f);
    radial_row("oblique_bent_child",6,0.3f,bearer.getMainVector(),child.getMainVector());
    radial_row("nominal_zero_center_even_oblique",6,0.0f,bearer.getMainVector(),child.getMainVector());
}
