#include <metal_stdlib>
using namespace metal;
constant float CURVE = 0.032;
constant float SNOW = 0.065;


constant float SWEEP = 0.073;

float grain(float2 p) {
    float3 a = fract(float3(p.xyx)*float3(.1031,.1030,.0973));
    a += dot(a, a.yzx + 33.33);
    return fract((a.x+a.y)*a.z)-.5;
}
float panel(float2 p, float2 halfsize, float r) {
    float2 d=abs(p)-halfsize+r;
    return min(max(d.x,d.y),0.)+length(max(d,0.))-r;
}
float pulse(float x,float span) {
    float u=clamp(1.-abs(x)/span,0.,1.);
    return u*u*(3.-2.*u);
}
// Fixed wear in glass coordinates. The grain above is the only moving noise.
constant float SCUFF = 1.0;

float cloud(float2 p) {
    float2 i=floor(p), f=fract(p);
    f=f*f*(3.-2.*f);
    return mix(mix(grain(i),grain(i+float2(1.,0.)),f.x),
               mix(grain(i+float2(0.,1.)),grain(i+1.),f.x),f.y);
}

// Paired light and dark edges taper toward the ends of a scratch.
float score(float2 p,float2 a,float2 b,float w,float fleck) {
    float2 v=b-a;
    float f=dot(p-a,v)/dot(v,v);
    float d=dot(p-a,normalize(float2(-v.y,v.x)))+.0009*f*(1.-f);
    float taper=smoothstep(0.,.16,min(f,1.-f));
    return taper*(.85+fleck)*(pulse(d,w)-.72*pulse(d-1.25*w,w));
}
float3 ageing(float3 color,float2 v,float2 size,float grit,float wear) {
    float2 p=(v-.5)*size/min(size.x,size.y);
    // Smooth phosphor falloff. Keep the glass perimeter free of mottling.
    float old=pulse(length((v-float2(.78,.30))*float2(1.,1.32)),.34);
    float fade=pulse(length((v-float2(.19,.79))*float2(1.,.94)),.26);
    color*=1.-.24*old-.14*fade;
    if(abs(p.x)>.29 || abs(p.y)>.31) {
        float flake=cloud(p*115.);
        float w=max(.00115,1.13/min(size.x,size.y));
        float mark=score(p,float2(.354,-.162),float2(.572,-.305),w,grit)
                 +.48*score(p,float2(.442,-.211),float2(.525,-.265),w,grit)
                 +.71*score(p,float2(.493,-.372),float2(.568,-.172),w,wear)
                 +.63*score(p,float2(-.604,.315),float2(-.378,.247),w,grit)
                 +.46*score(p,float2(-.564,.308),float2(-.447,.268),w,wear)
                 +.75*score(p,float2(-.272,.456),float2(-.178,.363),w,grit);
        float arc=length(p-float2(-.07,-.14))+.0007*flake;
        float wipe=pulse(arc-.572,.017)*pulse(p.x+.33,.21)*step(0.,p.y);
        color+=SCUFF*float3(1.,.94,.81)*(.155*mark+wipe*(.017+.022*sin(arc*1400.)));
    }
    return color;
}

kernel void crt(texture2d<float,access::sample> src [[texture(0)]],
                texture2d<float,access::write> dest [[texture(1)]],
                constant float4& params [[buffer(0)]], uint2 gid [[thread_position_in_grid]]) {
    if(gid.x>=dest.get_width() || gid.y>=dest.get_height())return;
    float2 fragCoord=float2(gid)+.5;
    float2 iResolution=float2(dest.get_width(),dest.get_height());
    float iTime=params.x;
    float damage=params.y;
    constexpr sampler samp(coord::normalized,address::clamp_to_edge,filter::linear);
    #define beam(p) src.sample(samp,(p)).rgb
    float2 size=iResolution.xy, uv=fragCoord/size, p=uv*2.-1.;
    float h=min(size.x,size.y), dx=1./h,t=iTime;
    float tick=floor(t*24.);
    float2 q=p*(1.+CURVE*p.yx*p.yx+.004*p*p);
    float2 glass=q*.5+.5;
    float d=panel(q*.5*size/h,size*.5/h-float2(.020),.067);
    float grit=grain(floor(fragCoord));
    float noise=grain(floor(fragCoord)+tick*float2(17.,43.));
    float outer=panel(p*.5*size/h,.5*size/h-.003,.026);
    float wear=grain(floor(fragCoord/3.));
    float3 casing=float3(.153,.157,.139)+grit*.060+wear*.025;
    casing+=(.086+.085*grit)*exp(-abs(outer)*h*.65);
    float light=.52-.47*q.y-.13*q.x;
    float3 bevel=float3(.067,.070,.065)+float3(.138,.130,.102)*light+grit*.031;
    float3 rim=mix(float3(.022,.019,.014),bevel,smoothstep(.002,.009,d));
    rim+=(.062+.046*wear)*exp(-abs(d-.011)*h*.6);
    rim=mix(rim,casing,smoothstep(.012,.014,d));
    rim+=float3(.20,.18,.14)*smoothstep(.32,.51,wear+.25*grit)*pulse(d-.011,.005);
    if(d>dx){dest.write(float4(rim,1.),gid);return;}

    // Fixed geometry. Only light and grain vary in time.
    float2 v=glass;
    float row=floor(glass.y*h*.57);
    float line=grain(float2(row,5.));
    float phase=fract(.139*t+.03);
    float fault=pulse(glass.y-phase,.067);
    float ripple=pulse(glass.y-phase+.040,.004);
    float hum=sin(6.2831853*(glass.y*1.8-t*.31));
    float2 px=1./size;
    float scale=clamp(h/760.,.80,2.5);
    float2 x=float2(px.x*scale,0.),y=float2(0.,px.y*scale);
    
    float3 raw=beam(v);
    float3 core=raw;
    float3 glow=.25*(beam(v+1.4*x)+beam(v-1.4*x)+beam(v+1.4*y)+beam(v-1.4*y));
    float3 halo=float3(0.);
    for(int i=0;i<8;i++){
        float a=6.2831853*(float(i)+.5)/8.;
        halo+=beam(v+(x*cos(a)+y*sin(a))*3.85);
    }
    halo*=.125;
    float3 color=mix(core,glow,.125)+.28*max(glow-.28,0.)+.21*max(halo-.28,0.);
    color+=.105*damage*max(beam(v-5.5*x)-.28,0.)+.043*damage*max(beam(v-10.*x)-.28,0.);
    float focus=smoothstep(.39,1.55,dot(q,q));
    color=mix(color,glow*1.15,.32*focus);
    color+=.055*damage*max(beam(v-8.*y)-.29,0.);
    if(params.z<1. && v.y>.163 && v.y<.765) {
        float trace=v.x-(params.z*.90+.05);
        color=mix(color,float3(.224,.216,.208),smoothstep(-.005,.004,trace));
        color+=pulse(trace,.014)*max(raw-.24,0.)*.46;
    }
    float scan=cos(6.2831853*(fragCoord.y+.18)/(h>1080.?4.:3.));
    float grille=cos(6.2831853*fragCoord.x/3.);
    color*=.981+(.085+.073*damage)*scan+.043*grille+.048*hum+.064*line;
    color+=SNOW*(.18+.82*damage)*(noise+.17*line)+.012*grit;
    color+=float3(1.,.89,.69)*((SWEEP*damage*(fault+1.32*ripple))*(.63+noise)+.007*hum);
    color+=damage*step(.485,noise)*step(.43,line)*.22;
    color*=1.045-.116*dot(q,q);
    if(damage>.8)color=ageing(color,v,size,grit,wear);
    color*=1.-.78*exp(min(0.,d)*46.);
    color+=float3(.035,.044,.038)*exp(-abs(d+.007)*h*.23)*max(q.y,0.);
    dest.write(float4(mix(clamp(color,0.,1.),rim,smoothstep(-dx,dx,d)),1.),gid);
}
