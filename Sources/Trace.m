#import "Glow.h"
#import <simd/simd.h>

typedef simd_float2 P;
typedef simd_float4 Ink;
typedef struct { unsigned char *data; size_t stride; int w,h; } Screen;
typedef struct { P p,wing; float z; } Node;
typedef struct { int i,lo,hi,group; float z; } Segment;
static int depth(const void *lhs,const void *rhs){
    const Segment *a=lhs,*b=rhs;
    return a->z == b->z ? a->i-b->i : (a->z>b->z ? 1:-1);
}
static inline Ink rgb(NSColor *color) {
    NSColor *v=[color colorUsingColorSpace:NSColorSpace.sRGBColorSpace];
    return (Ink){v.redComponent*255,v.greenComponent*255,v.blueComponent*255,255};
}
// A round, antialiased vector stroke, directly in the workstation's 2x RGBA bitmap.
static void beam(Screen s,P a,P b,float radius,Ink ink,bool butt) {
    P lo=simd_min(a,b)-radius-.5f,hi=simd_max(a,b)+radius+.5f;
    int x0=MAX(0,(int)lo.x),x1=MIN(s.w,(int)hi.x+1);
    int y0=MAX(0,(int)lo.y),y1=MIN(s.h,(int)hi.y+1);
    P v=b-a;
    float d=1.f/fmaxf(simd_length_squared(v),1e-7f);
    for(int y=y0;y<y1;y++){
        unsigned char *row=s.data+y*s.stride;
        for(int x=x0;x<x1;x++){
            P q=(P){x+.5f,y+.5f}-a;
            float t=simd_dot(v,q)*d;
            if(butt && (t<0 || t>1)) continue;
            P r=q-v*fminf(1,fmaxf(0,t));
            float k=radius+.5f-sqrtf(simd_dot(r,r));
            if(k<=0) continue;
            unsigned char *dst=row+4*x;
            k=fminf(1,k);
            for(int i=0;i<3;i++) dst[i]=dst[i]+k*(ink[i]-dst[i])+.5f;
            dst[3]=255;
        }
    }
}
static P point(P a,P b,P c,P d,float t) {
    float v=1-t;
    return (v*v*v)*a+(3*v*v*t)*b+(3*v*t*t)*c+(t*t*t)*d;
}
#include "../Vendor/xdrfile/xdrfile_xtc.h"
void *glowXTCOpen(const char *file){ return xdrfile_open(file,"r"); }
int glowXTCFrame(void *stream,int64_t offset,int n,float *xyz,float *ps){
    int step; float prec; matrix box;
    if(xdr_seek(stream,offset,SEEK_SET)) return -1;
    return read_xtc(stream,n,&step,ps,box,(rvec*)xyz,&prec);
}
void glowXTCClose(void *stream){ xdrfile_close(stream); }

// Orthographic projection. Only consecutive sites within a continuous chain
// are connected. Point clouds deliberately have no inferred chemical bonds.
void GlowTrace(CGContextRef context,const float *xyz,const uint8_t *links,int count,
               double x,double y,double scale,double yaw,double pitch,double radius,
               BOOL large,NSColor *light,NSColor *background) {
    CGContextFlush(context);
    Screen screen={CGBitmapContextGetData(context),CGBitmapContextGetBytesPerRow(context),
        (int)CGBitmapContextGetWidth(context),(int)CGBitmapContextGetHeight(context)};
    if (!screen.data || screen.w!=2048 || screen.h!=1536 || count<=0) return;
    float co=cos(yaw),si=sin(yaw),cp=cos(pitch),sp=sin(pitch),k=2*scale;
    Ink high=rgb(light),base=rgb(background);
    Node *pts=calloc(count,sizeof(Node));
    Segment *seg=calloc(count,sizeof(Segment));
    if(!pts || !seg){free(pts);free(seg);return;}
    int n=0;
    for (int i=0;i<count;i++){
        const float *v=xyz+i*4;
        float q=co*v[2]-si*v[0];
        pts[i].p=(P){2*x+k*(co*v[0]+si*v[2]),2*y-k*(cp*v[1]-sp*q)};
        pts[i].z=cp*q+sp*v[1];
        if(i>0 && links[i]){
            seg[n++]=(Segment){i-1, i>1 && links[i-1]?i-2:i-1,
                 (i+1<count && links[i+1]) ? i+1:i, 1,(pts[i-1].z+pts[i].z)*.5f};
        } else if(i+1==count || !links[i+1]){
            seg[n++]=(Segment){i,i,i,0,pts[i].z};
        }
    }
    qsort(seg,n,sizeof(Segment),depth);
    for(int j=0;j<n;j++){
        Segment z=seg[j]; int i=z.i;
        float depth=fminf(1,fmaxf(0,.5f+.5f*z.z/fmax(radius,.001)));
        Ink ink=base+(high-base)*(.35f+.65f*depth);
        P b=pts[i].p;
        if(!z.group){
            beam(screen,b,b,large?3.1:2.1,ink,false);
            continue;
        }
        P d=pts[i+1].p;
        P u=(d-pts[z.lo].p)/6,w=(pts[z.hi].p-b)/6;
        float width=(large?2.55f:1.85f)*(.86f+.35f*depth);
        int steps=large?6:4;
        P mid[7];
        for(int m=0;m<=steps;m++) mid[m]=point(b,b+u,d-w,d,(float)m/steps);
        for(int m=0;m<steps;m++) beam(screen,mid[m],mid[m+1],width+1.65f,base,true);
        for(int m=0;m<steps;m++) beam(screen,mid[m],mid[m+1],width,ink,false);
        if(large) beam(screen,b,b,width+1.0f,ink,false);
    }
    free(pts);free(seg);
}
