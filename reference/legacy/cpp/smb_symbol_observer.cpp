#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <cmath>
#include "Symbole.h"

// Parse and transform the actual native SMB using the original header methods.
// No reconstructed/analytic replacement for either its polygon data or mapping.
int main(int argc,char **argv) {
    if(argc!=18)return 2;
    Symbole symbol; symbol.read(argv[1],0);
    if(symbol.NbPts()<=0||symbol.NbFaces()<=0)return 3;
    const float bottom=std::strtof(argv[3],NULL),top=std::strtof(argv[4],NULL);
    const float length=std::strtof(argv[5],NULL);
    float main[3],secondary[3],normal[3],translation[3];
    for(int i=0;i<3;++i) {
        main[i]=std::strtof(argv[6+i],NULL);
        secondary[i]=std::strtof(argv[9+i],NULL);
        normal[i]=std::strtof(argv[12+i],NULL);
        translation[i]=std::strtof(argv[15+i],NULL);
    }
    // Exact ObjFormat::printRecord basis, including Float32 length scaling.
    float mat[12]={main[1]*length,normal[1],secondary[1],translation[1],
        -main[0]*length,-normal[0],-secondary[0],-translation[0],
        main[2]*length,normal[2],secondary[2],translation[2]};
    symbol.CalculerPoints(bottom,top,mat);
    std::printf("{\"name\":\"%s\",\"native_matrix12\":[",argv[2]);
    for(int i=0;i<12;++i)std::printf("%s%.17g",i?",":"",double(mat[i]));
    std::printf("],\"reference_vertices\":[");
    for(int i=0;i<symbol.NbPts();++i) {
        Pcoord *p=symbol.getCoordByAdress(i);
        std::printf("%s[%.17g,%.17g,%.17g]",i?",":"",double(p->px),double(p->py),double(p->pz));
    }
    std::printf("],\"reference_normals\":[");
    for(int i=0;i<symbol.NbPts();++i) {
        Pcoord *p=symbol.getCoordByAdress(i);
        std::printf("%s[%.17g,%.17g,%.17g]",i?",":"",double(p->nx),double(p->ny),double(p->nz));
    }
    std::printf("],\"uv\":[");
    for(int i=0;i<symbol.NbPts();++i) {
        Pcoord *p=symbol.getCoordByAdress(i);
        std::printf("%s[%.17g,%.17g]",i?",":"",double(p->u),double(p->v));
    }
    std::printf("],\"native_polygons\":[");
    for(int i=0;i<symbol.NbFaces();++i) {
        Face *face=symbol.getFaceByAdress(i);std::printf("%s[",i?",":"");
        for(int j=0;j<face->NbPts();++j) {
            int index=face->getPointByAdress(j)->getIndex();
            if(index<0||index>=symbol.NbPts())return 4;
            std::printf("%s%d",j?",":"",index+1);
        }
        std::printf("]");
    }
    std::printf("],\"face_types\":[");
    for(int i=0;i<symbol.NbFaces();++i)std::printf("%s%d",i?",":"",symbol.getFaceByAdress(i)->getType());
    std::printf("],\"face_dimensions\":[");
    for(int i=0;i<symbol.NbFaces();++i)std::printf("%s%d",i?",":"",symbol.getFaceByAdress(i)->getDim());
    std::printf("],\"vertices\":[");
    for(int i=0;i<symbol.NbPts();++i) {
        Pcoord *p=symbol.getCoordTravByAdress(i);
        std::printf("%s[%.17g,%.17g,%.17g]",i?",":"",double(p->px),double(p->py),double(p->pz));
    }
    std::printf("],\"normals\":[");
    for(int i=0;i<symbol.NbPts();++i) {
        Pcoord *p=symbol.getCoordTravByAdress(i);
        std::printf("%s[%.17g,%.17g,%.17g]",i?",":"",double(p->nx),double(p->ny),double(p->nz));
    }
    std::puts("]}");
}
