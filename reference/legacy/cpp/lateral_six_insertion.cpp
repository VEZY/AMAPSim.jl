// Reuse the pinned four-case observer without changing its source or outputs.
#define main original_attachment_primary_main
#include "attachment_and_primary.cpp"
#undef main

struct AuthoredFrame { double axis[3][3]; };
double dot3(const double *a,const double *b) {
    return a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
}
void unit3(double *v) {
    const double magnitude=std::sqrt(dot3(v,v));
    for(int i=0;i<3;++i) v[i]/=magnitude;
}
void cross3(const double *a,const double *b,double *out) {
    out[0]=a[1]*b[2]-a[2]*b[1];
    out[1]=a[2]*b[0]-a[0]*b[2];
    out[2]=a[0]*b[1]-a[1]*b[0];
}
AuthoredFrame authored(double x,double y,double roll) {
    AuthoredFrame frame={{{x,y,1.0},{0,0,0},{0,0,0}}};
    double *main=frame.axis[0],*secondary=frame.axis[1],*normal=frame.axis[2];
    unit3(main);
    secondary[0]=1.0-main[0]*main[0];
    secondary[1]=-main[0]*main[1]; secondary[2]=-main[0]*main[2];
    unit3(secondary); cross3(main,secondary,normal);
    double rolled[3];
    for(int i=0;i<3;++i) rolled[i]=std::cos(roll)*secondary[i]+std::sin(roll)*normal[i];
    for(int i=0;i<3;++i) secondary[i]=rolled[i];
    cross3(main,secondary,normal); return frame;
}
Matrix4 native_frame(const AuthoredFrame &frame) {
    Matrix4 m;
    m.setMainVector(frame.axis[0][0],frame.axis[0][1],frame.axis[0][2]);
    m.setSecondaryVector(frame.axis[1][0],frame.axis[1][1],frame.axis[1][2]);
    m.setNormalVector(frame.axis[2][0],frame.axis[2][1],frame.axis[2][2]);
    return m;
}
void authored_vector(const double *v) {
    std::printf("[%.17g,%.17g,%.17g]",v[0],v[1],v[2]);
}
void lateral_row(const char *name,double x,double y,float insertion=0.7f,
        float phyllotaxy=2.3f,double roll=0.7) {
    const AuthoredFrame input=authored(x,y,roll);
    const Matrix4 current=native_frame(input);
    Matrix4 reference=current;
    const bool guarded=std::fabs(reference(0,2))<.0001 && std::fabs(reference(1,2))<.0001;
    guard(reference);
    const Matrix4 rmain=Matrix4::axisRotation(reference.getMainVector(),phyllotaxy);
    const Matrix4 rnormal=Matrix4::axisRotation(reference.getNormalVector(),-insertion);
    // Native source expression associates matrix products from the left.
    Matrix4 result=rmain*rnormal*current;
    Matrix4 nested=rmain*(rnormal*current);
    level(result,result.getMainVector()); level(nested,nested.getMainVector());
    double maximum=0;
    for(int i=0;i<3;++i) for(int j=0;j<3;++j)
        maximum=std::fmax(maximum,std::fabs(double(result(i,j))-double(nested(i,j))));
    std::printf("{\"kind\":\"lateral_mode6\",\"name\":\"%s\","
        "\"insertion_type\":6,\"realized_insertion\":%.17g,"
        "\"realized_phyllotaxy\":%.17g,\"guard_applied\":%s,"
        "\"source_vs_nested_max\":%.17g,\"input_main\":",name,
        double(insertion),double(phyllotaxy),guarded?"true":"false",maximum);
    authored_vector(input.axis[0]);
    std::printf(",\"input_secondary\":"); authored_vector(input.axis[1]);
    std::printf(",\"input_normal\":"); authored_vector(input.axis[2]);
    std::printf(",\"native_input\":{"); columns(current);
    std::printf("},\"guarded_reference_main\":"); vector(reference.getMainVector());
    std::printf(","); columns(result);
    std::printf(",\"nested\":{"); columns(nested); std::puts("}}");
}
int main() {
    const float epsilon=1.0e-4f;
    lateral_row("x_below_epsilon",std::nextafter(epsilon,0.0f),0.0);
    lateral_row("x_float32_epsilon",epsilon,0.0);
    lateral_row("x_above_epsilon",std::nextafter(epsilon,1.0f),0.0);
    lateral_row("y_float32_epsilon",0.0,epsilon);
    lateral_row("y_above_epsilon",0.0,std::nextafter(epsilon,1.0f));
    lateral_row("negative_xy_inside",-5e-5,-6e-5);
    lateral_row("nonvertical_control",0.3,-0.4);
    lateral_row("zero_insertion_separate_reference",0.0,0.0,0.0f,2.3f,-0.8);
}
