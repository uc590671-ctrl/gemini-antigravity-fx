import Foundation

/// A six-fold ribbon sculpture drawn in Metal. No bitmap or app access is needed at playback.
enum Knot {
    static let source = #"""
struct Filament {
    float2 nearest;
    float2 tangent;
    float travel;
    float dist;
};

inline void consider(thread Filament& best, float2 p, float2 q, float2 dir, float s) {
    float d=length(p-q);
    if (d<best.dist) {
        best.nearest=q;
        best.tangent=dir;
        best.travel=s;
        best.dist=d;
    }
}

// A strand rises along one edge of a hexagon, turns a corner, then curls
// beneath the next strand. Distances are measured along the centre line.
inline Filament threadPath(float2 p, float head) {
    const float R=18.0;
    const float2 a=float2(-11.65,6.72613), b=float2(-11.65,-20.17840);
    const float2 c=float2(14.825,-14.67913);
    const float2 dir=float2(0.866025404,-0.5);
    const float first=26.90453, second=47.08293;
    Filament hit={a,float2(0,-1),0.0,500.0};
    float j=clamp(a.y-p.y,0.0,min(first,head));
    consider(hit,p,a-float2(0,j),float2(0,-1),j);
    if(head>first) {
        j=clamp(dot(p-b,dir),0.0,min(second-first,head-first));
        consider(hit,p,b+dir*j,dir,j+first);
    }
    if(head>second) {
        float2 delta=rot2(p-c,0.8665537);
        float arc=clamp(atan2(delta.y,delta.x)+1.2278414,0.0,(head-second)/R);
        float theta=arc-2.0943951;
        float2 radial=float2(cos(theta),sin(theta));
        consider(hit,p,c+R*radial,float2(-radial.y,radial.x),second+R*arc);
    }
    return hit;
}

inline float3 polish(float2 p, float2 lateral, float dist, float u, float t, float angle, bool vintage) {
    // Rounded shoulders with a flatter polished face and a shadow under each crossing.
    float s=sat(dist);
    float v=0.32*s+0.68*s*s*s;
    float3 n=normalize(float3(lateral*v,sqrt(max(0.001,1.0-v*v))));
    float3 r=reflect(float3(0,0,-1),n);
    float3 mint=float3(0.26,1.0,0.81), frost=float3(0.90,1.0,1.0);
    float3 deep=float3(0.015,0.139,0.184);
    float3 jade=float3(0.008,0.63,0.51);
    float3 blue=float3(0.26,0.58,0.96);
    float3 pearl=float3(0.84,0.99,0.98);
    float sway=0.27*sin(3.2*t-1.72);
    float key=dot(r,float3(-0.46,-0.79,0.36))+sway;
    float strip=dot(r,float3(0.85,-0.26,0.36))-0.07-0.18*cos(t*2.4);
    float sh=dot(p,float2(0.018,-0.021))+0.29*r.y+0.15*cos(2.0*t+angle);
    float3 spectral=mix(blue,jade,0.36+0.32*sin(2.1*angle+0.35)+0.25*cos(t*2.0+u*3.8));
    float3 tint=mix(spectral,mint,smoothstep(-0.68,0.62,sh));
    float3 col=mix(tint,pearl,0.33+0.36*smoothstep(-0.48,0.78,sh+key)+0.14*cos(u*11.0+t));
    col=mix(col,deep,0.52*beam((key+0.42)*4.3)+0.24*beam((strip+0.28)*8.0));
    col=mix(col,mint,0.51*beam((s-0.70)*8.2));
    col=mix(col,frost,sat(0.71*beam((key-0.74)*5.0)+0.55*beam(strip*10.5)+0.32*beam((s-0.87)*22.0)));
    if(vintage) {
        float3 rainbow=0.55+0.43*cos(angle-3.8*t+u*2.4+float3(0.0,2.1,4.2));
        col=mix(col,rainbow,0.47);
    }
    float sweep=beam((dot(p,float2(0.75,0.42))+44.0-88.0*smoothstep(0.47,1.33,t))/6.3);
    col=mix(col,float3(1.0),sweep*0.72+0.18*smoothstep(0.84,1.0,s));
    float ao=0.64*beam(u*14.8)+0.67*beam((1.0-u)*14.8);
    return mix(col,deep,ao);
}

fragment float4 knotFragment(FullscreenOut in [[stage_in]],constant Uniforms& u [[buffer(0)]],
                             constant uint& classic [[buffer(1)]]) {
    float md=min(u.resolution.x,u.resolution.y);
    float2 p=(in.position.xy-0.5*u.resolution)/md;
    float t=u.time, px=1.0/md;
    bool vintage=classic!=0;
    float end=smoothstep(u.duration-(vintage ? 0.62:0.47),u.duration,t);
    float fade=smoothstep(0.0,0.145,t)*(1.0-end);
    float4 bg=paint(float3(0.015,0.040,0.07),u.dimStrength*spot(p*float2(1.6,2.3))*fade);
    if (fade<0.0001 || abs(p.x)>0.57 || abs(p.y)>0.48) return bg;
    float open=easeOutCubic((t-0.015)/0.77);
    float2 w=p+float2(0.0,u.heroShiftY*easeOutCubic(t/0.68)+0.018*end+0.0016*sin(t*3.6));
    float x=w.x;
    float3 night=float3(0.013,0.08,0.121);
    float3 jade=float3(0.05,0.84,0.61);
    float3 ice=float3(0.70,1.0,0.97);
    float3 blue=float3(0.21,0.58,0.98);
    float3 hue=mix(jade,blue,smoothstep(-0.15,0.19,x+0.32*w.y));
    float shadow=spot((p-float2(0.0,0.102-0.014*end))*float2(6.5,14.9));
    float sign=step(0.001,u.heroShiftY)*smoothstep(0.38,0.92,t)*(vintage ? 0.0:1.0);
    float4 col=paint(night,0.50*spot(w*float2(7.75,8.2))*open+0.27*shadow*sign);
    col=overPremul(col,paint(float3(0.15,0.50,0.56),0.13*shadow*sign));
    float air=(1.0-0.62*smoothstep(0.79,1.89,t));
    col=overPremul(col,paint(hue,(0.24*spot(w*float2(6.4,8.5))+0.15*spot(w*12.4))*air));
    // Two translucent jets twist about a shared axis as the six leads turn.
    float tail=beam(x/(0.115+0.142*open))*(1.0-smoothstep(0.34,0.54,abs(x)));
    if (abs(w.y)<0.31 && tail>0.001) {
        float bend=(0.026+0.025*open)*sin(x*17.0-2.25*t+0.73);
        float a=0.015*cos(9.3*x+2.45*t)+bend-0.039*x;
        float b=0.012*sin(24.0*x-1.56*t)-bend+0.084*x;
        float width=0.018+0.021*open*(0.59+0.41*cos(18.0*x+3.05*t));
        float3 opal=mix(float3(0.43,0.75,1.0),float3(0.42,1.0,0.85),smoothstep(-0.17,0.13,x));
        col=overPremul(col,silk(w.y-a,width,px,air*tail*0.96,hue,t*4.1));
        col=overPremul(col,silk(b-w.y,width*0.86,px,air*tail*0.75,opal,2.8*t));
    }
    float flare=beam((t-0.14)/0.145);
    col=overPremul(col,paint(ice,flare*(0.72*spot(w*38.0)+0.44*spot(w*float2(10,345)))));
    float size=(0.00212+0.00007*beam((t-0.55)/0.18)) * (0.69+0.31*open) * (1.0-0.11*end);
    if (length(w)<size*59.0) {
        float roll=-0.88*(1.0-open)+0.035*sin(2.9*t-1.7)+0.15*end;
        float2 P=w/size;
        float aa=px/size;
        float4 upper=0.0, lower=0.0;
        float zmax=-10.0;
        float halo=0.0, tips=0.0;
        for(int i=0;i<6;i++) {
            float theta=float(i)*1.047197551+roll;
            float2 q=rot2(P,-theta);
            float k=sat((t-0.025-float(i%3)*0.021)/0.61);
            float progress=k*k*(3.0-2.0*k);
            float head=91.2852*progress;
            float radius=(vintage ? 2.63:2.52)*(0.43+0.57*smoothstep(0.0,0.35,k));
            Filament hit=threadPath(q,head);
            float d=hit.dist;
            float u0=hit.travel/91.2852;
            float trav=beam((head-hit.travel)/3.0)*(1.0-smoothstep(0.74,1.0,k));
            halo+=beam(d/5.3)*0.16;
            tips+=trav*beam(d/4.6);
            float mask=1.0-smoothstep(radius-aa*0.68,radius+aa*0.68,d);
            if(mask<0.0001 || k<=0.0) continue;
            float2 normal=rot2((q-hit.nearest)/max(0.0001,d),theta);
            float3 metal=polish(P,normal,d/radius,u0,t,theta,vintage);
            metal=mix(metal,float3(1),0.86*trav);
            float4 layer=paint(metal,mask);
            float z=min(u0,1.0-u0);
            if (z>zmax) { lower=overPremul(lower,upper); upper=layer; zmax=z; }
            else { lower=overPremul(lower,layer); }
        }
        col=overPremul(col,paint(hue,halo+0.48*tips));
        col=overPremul(col,overPremul(lower,upper));
        col=overPremul(col,paint(ice,tips*0.53));
    }
    return overPremul(bg,col*fade*(1.0-smoothstep(0.40,0.48,abs(p.y))));
}
"""#
}
