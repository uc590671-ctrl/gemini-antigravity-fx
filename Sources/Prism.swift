import Foundation

/// The two launch sequences share a studio light rig, but have different silhouettes,
/// camera motion, caustics and wakes. The original login greeting uses its own shaders.
enum Prism {
    static let source = #"""

// MARK: - Crystal studio
inline float beam(float x) { return exp2(-1.442695*x*x); }
inline float spot(float2 p) { return exp2(-1.442695*dot(p,p)); }
inline float4 paint(float3 rgb, float alpha) { float a = sat(alpha); return float4(sat(rgb)*a, a); }

inline float3x3 orient(float yaw, float pitch, float roll) {
    float s=sin(yaw), c=cos(yaw), a=sin(pitch), b=cos(pitch), j=sin(roll), k=cos(roll);
    return float3x3(k,j,0,-j,k,0,0,0,1) * float3x3(c,0,-s,0,1,0,s,0,c)
        * float3x3(1,0,0,0,b,a,0,-a,b);
}

// Orthographic intersections with both halves of a curved lens z^2 = H(x,y).
// R stores H, GB its two derivatives. The rim is where the two roots coalesce.
inline float4 lensSurface(texture2d<float> lens, float2 coord) {
    constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
    return lens.sample(s, coord + 0.5, level(0.0));
}

inline float4 crystal(texture2d<float> lens, float2 screen, float3x3 model, float px, float t, bool star) {
    float3 ray = transpose(model)*float3(0,0,1);
    float3 pt = transpose(model)*float3(screen,0);
    float2 slope = ray.xy/ray.z;
    float2 st = pt.xy - slope*pt.z;
    float4 f = lensSurface(lens, st);
    if (f.w > 0.058) return 0.0;
    float a = 1.0+0.35*dot(slope,slope);
    float m = clamp(0.5*dot(f.yz,slope)/a,-0.067,0.067);
    float4 mid = lensSurface(lens, st+slope*m);
    m += clamp((0.5*dot(mid.yz,slope)-m)/a,-0.012,0.012);
    mid = lensSurface(lens, st+slope*m);
    float d = mid.x - m*m;
    float dist = -d / max(0.006, length(float3(-mid.yz,2.0*m)));
    float cover = 1.0-smoothstep(-0.73*px,0.73*px,dist);
    if (cover < 0.001) return 0.0;
    float z = m+sqrt(max(0.0,d)/a);
    for (int i=0;i<2;i++) {
        float4 hf=lensSurface(lens,st+slope*z);
        z += clamp((hf.x-z*z)/max(0.006,2.0*z-dot(hf.yz,slope)),-0.020,0.020);
    }
    float2 p=st+slope*z;
    float4 hf=lensSurface(lens,p);
    float3 n=normalize(model*float3(-hf.yz,2.0*z+0.0001));
    float nz=sat(n.z);
    float3 rayOut=reflect(float3(0,0,-1),n);

    // Two softly moving strip lights are reflected in the front surface.
    float pan = 0.24*sin(t*2.8-0.65)-0.45*(1.0-smoothstep(0.19,0.94,t));
    float3 r=rayOut;
    r.xy=rot2(r.xy, (star ? 0.54 :-0.34)+0.18*sin(t*2.2));
    float strip = r.y+0.66-0.31*r.z-0.12*r.x*r.x+pan*0.44;
    float box = (0.58*beam(strip*7.2)+0.36*beam((strip-0.15)*30.0))*
                smoothstep(-0.93,0.06,-r.x+0.14)*smoothstep(-0.95,0.05,r.z);
    float slash = r.x - 0.72 + 0.22*r.y - pan*0.60;
    float shine = beam(slash*10.0)*smoothstep(-0.08,0.38,r.z);
    float pearl = spot((r.xy-float2(-0.52+pan,-0.49))*float2(2.6,1.9))*smoothstep(-0.15,0.35,r.z);

    // Approximate internal refraction through the local thickness. Soft coloured
    // backlights bend in opposite directions at the centre and at grazing angles.
    float3 transmitted=refract(float3(0,0,-1),n,0.685);
    float2 q=p + transmitted.xy*max(0.0,z-m)*1.68;
    float3 blue=float3(0.125,0.35,0.99);
    float3 aqua=float3(0.21,0.91,1.00);
    float3 lilac=float3(0.69,0.49,1.0);
    float3 warm=float3(1.0,0.68,0.49);
    float3 pink=float3(1.0,0.44,0.72);
    float3 ink=float3(0.050,0.086,0.33);
    float3 milky=float3(0.945,0.978,1.0);
    float3 base;
    float path;
    if (star) {
        path=q.x*2.9+q.y*4.7+0.29*n.x+0.13*sin(8.0*p.x+t*2.5)+0.21*pan;
        base=mix(lilac,blue,smoothstep(-0.56,0.08,path));
        base=mix(base,aqua,smoothstep(0.16,0.90,path));
        base=mix(base,pink,smoothstep(-0.07,0.18,-q.y-q.x*0.45-0.034*n.x));
        base=mix(base,warm,smoothstep(0.06,0.20,-p.x-p.y*0.38));
        base=mix(base,float3(0.26,0.99,0.84),smoothstep(0.02,0.22,p.y-0.27*p.x));
    } else {
        path=5.2*q.y-1.7*q.x+0.26*n.y+0.26*sin(12.0*p.x+t*1.4)+0.23*pan;
        base=mix(lilac,blue,smoothstep(-1.05,-0.25,path));
        base=mix(base,aqua,smoothstep(-0.37,0.67,path));
        base=mix(base,float3(0.15,0.41,1.0),smoothstep(0.76,1.49,path));
        base=mix(base,mix(warm,pink,smoothstep(-0.10,0.10,q.x)),smoothstep(0.13,0.26,-p.y+0.04*n.y));
    }
    float veil=path+0.17*r.z-0.18*sin(t*2.65);
    float3 col=mix(ink,base,0.65+0.27*beam(veil*2.8));
    col=mix(col,ink,0.54*beam((veil+0.38)*5.6)+0.26*beam((r.z+0.33)*5.0));
    col=mix(col,milky,0.53*beam((veil-0.11)*3.2)+0.20*beam((veil-0.31)*13.0));
    float3 spectrum=0.5+0.5*cos(nz*10.0+float3(1.4,3.7,5.4)+1.2*n.x+pan);
    float3 edge=mix(base,0.48+0.52*spectrum,0.64);
    float caustic=0.78*beam((nz-0.51-0.12*n.y)*10.0)+0.52*beam((nz-0.25)*16.0);
    col=mix(col,edge,caustic);
    col+=0.11*pow(sat(1.0-nz),2.0)+0.14*base;
    col=mix(col,1.0-box*float3(0.02,0.014,0.01),sat(box+0.44*pearl+0.41*shine));
    col+=0.22*pearl+0.13*shine;
    float rimLight=sat(0.52-0.45*n.y+0.23*n.x+0.22*sin(5.2*n.x+t*3.5));
    float rim=1.0-smoothstep(0.0,max(0.0068,1.25*px),-dist);
    col=mix(col,mix(edge,milky,0.29+0.71*rimLight),rim*0.98);
    // A travelling light sweeps over the facets once as the lens turns.
    float sweep=smoothstep(0.22,1.05,t);
    float glint=beam((p.x+0.64*p.y+0.068*n.x+0.44-0.88*sweep)*18.0);
    col=mix(col,milky,glint*(0.36+0.45*rim));
    return paint(col,cover);
}

// A thin sheet of scattered light, evaluated analytically in screen space.
// The edge, diffraction and haze share a centreline to avoid detached outlines.
inline float4 silk(float d, float width, float px, float fade, float3 hue, float phase) {
    float v=d/width;
    float lip=beam(d/max(0.00064,px*0.70));
    float body=beam((v-0.27)*1.55);
    float filaments=0.5+0.5*cos(43.0*v+phase);
    float wisp=beam((v-0.65)*2.80)*(0.04+0.056*filaments);
    float core=beam(v*8.2);
    float echo=beam((v-0.88)*min(27.0,width/px));
    float alpha=fade*(0.34*lip+0.20*core+0.30*body+wisp+0.11*beam(v*0.53)+0.09*echo);
    float3 col=mix(hue,float3(0.91,0.97,1.0),sat(0.51*lip+0.24*core));
    return paint(col, alpha);
}

fragment float4 prismFragment(FullscreenOut in [[stage_in]], constant Uniforms& u [[buffer(0)]],
                             texture2d<float> lens [[texture(0)]]) {
    float md=min(u.resolution.x,u.resolution.y);
    float px=1.0/md;
    float2 p=(in.position.xy-0.5*u.resolution)/md;
    float t=u.time;
    bool star=u.mode==0;
    float lift=u.heroShiftY;
    float end=smoothstep(u.duration-0.47,u.duration,t);
    float fade=smoothstep(0.0,0.145,t)*(1.0-end);
    float4 backdrop=paint(float3(0.017,0.024,0.065),u.dimStrength*spot(p*float2(1.6,2.3))*fade);
    if(abs(p.x)>0.57 || abs(p.y)>0.48 || fade<0.0001) return backdrop;
    float rise=easeOutCubic((t-0.10)/(star ? 0.62 : 0.80));
    float ease=smoothstep(0.08,0.61,t);
    float offset=(star?0.011:0.106)*(1.0-rise)-lift*easeOutCubic(t/0.70)
        - (star ? 0.017:0.047)*end - (star?0.0016:0.004)*sin(3.95*t-1.65);
    float2 c=p-float2(0.0,offset);
    float2 w=p+float2(0.0,lift*easeOutCubic(t/0.70)+0.014*end);
    float x=w.x;
    float3 violet=float3(0.53,0.35,1.0);
    float3 cyan=float3(0.12,0.79,1.0);
    float3 amber=float3(1.0,0.62,0.43);
    float3 ice=float3(0.85,0.94,1.0);
    float3 night=float3(0.032,0.049,0.124);
    float signature=step(0.001,lift)*smoothstep(0.38,0.92,t);
    float shadow=spot((p-float2(0,0.102-0.014*end))*float2(6.5,14.9));
    float4 col=paint(night,0.29*spot(c*float2(7.4,8.1))*ease+0.26*shadow*signature);
    col=overPremul(col,paint(mix(float3(0.27,0.28,0.68),float3(0.18,0.46,0.72),
                             smoothstep(-0.14,0.14,x)),0.16*shadow*signature));
    float2 a=rot2(c,star ? 0.47:-0.35);
    float3 glow=mix(violet,cyan,smoothstep(-0.145,0.132,a.x));
    float window=smoothstep(0.04,0.40,t)*(1.0-0.40*smoothstep(0.54,1.69,t));
    col=overPremul(col,paint(glow,window*(0.28*spot(a*float2(5.75,8.9))+0.19*spot(c*12.0))));
    float extent=mix(0.105,0.265,easeOutCubic(t/0.84));
    float tail=beam(x/extent)*(1.0-smoothstep(0.31,0.53,abs(x)));
    float env=(1.0-0.69*smoothstep(0.66,1.93,t))*tail;
    if (abs(w.y)<0.35 && env>0.001) {
        // A glint travels out along the wave and vanishes well before the handwriting ends.
        float glide=0.27*easeOutCubic((t-0.16)/1.21);
        float accent=(beam((x-glide)/0.026)+beam((x+0.9*glide)/0.043))*beam((t-0.65)/0.50);
        if (star) {
            float open=smoothstep(0.03,0.81,t);
            float pulse=0.36+0.64*open;
            float dy=0.054*sin(13.0*x+0.74*t+0.46)*pulse;
            float line=0.24*x-dy-0.014*open-0.021*sin(x*20.0-1.9*t);
            float back=-0.19*x+0.045*sin(14.0*x-1.4*t+1.46)*pulse;
            float3 cold=mix(violet,cyan,smoothstep(-0.10,0.20,x));
            float3 hot=mix(amber,float3(0.91,0.40,0.88),smoothstep(-0.28,0.06,x));
            float width=0.012+0.039*open*(0.62+0.38*cos(x*22.0+2.8*t));
            col=overPremul(col,silk(w.y-back,width,px,0.88*env,mix(hot,violet,smoothstep(-0.12,0.0,x)),t*5.0));
            col=overPremul(col,silk(line-w.y,width*0.82,px,env,cold,2.0*t));
            float shine=beam((w.y-(x>0.0 ? line : back))/0.004);
            col=overPremul(col,paint(ice,accent*shine*tail*0.64));
        } else {
            float tension=0.036+0.127*easeOutCubic(t/0.87);
            float crest=beam(x/(0.082+0.055*rise));
            float y=0.074-crest*tension+0.017*sin(x*17.0-t*2.1)+0.006*cos(31.0*x+1.4*t);
            float cascade=0.088-0.046*beam(x/0.20)+0.028*sin(13.0*x+2.0*t-0.9);
            float width=0.012+0.04*rise*(0.67+0.33*sin(17.0*x+1.74*t));
            float3 cold=mix(cyan,violet,smoothstep(-0.15,0.20,x));
            col=overPremul(col,silk(w.y-y,width,px,1.08*env,cold,t*3.0));
            col=overPremul(col,paint(ice,accent*beam((w.y-y)/0.004)*tail*0.68));
            col=overPremul(col,silk(cascade-w.y,0.031,px,0.70*env,mix(violet,cyan,0.5+0.5*sin(11.0*x-t)),t*4.0));
        }
    }

    float spark=beam((t-0.235)/0.156);
    float2 flash=w-float2(0,star?0.0:0.052);
    float energy=spot(flash*24.0)+0.63*spot(flash*float2(7.0,367.0));
    col=overPremul(col,paint(ice,spark*energy));
    float turn=easeOutCubic((t-0.14)/0.76);
    float yaw=(star?-0.84:0.41)*(1.0-turn)+0.067*sin(t*3.3-1.8)+end*0.17;
    float pitch=(star?0.29:-0.72)*(1.0-turn)+0.045*cos(t*3.02)+end*(star?-0.12:0.19);
    float roll=(star?-0.46:0.08)*(1.0-turn)+0.012*sin(3.2*t-1.4);
    float size=star ? (0.029+0.278*easeOutCubic((t-0.122)/0.59)) : (0.202+0.122*rise);
    size*=(1.0+0.026*beam((t-0.53)/0.17)-0.086*end);
    float opacity=smoothstep(0.115,0.35,t);
    if (max(abs(c.x),abs(c.y))<0.37*size && opacity>0.0001) {
        float4 gem=crystal(lens,c/size,orient(yaw,pitch,roll),px/size,t,star);
        col=overPremul(col,gem*opacity);
    }
    // Brief highlight at the top edge, with no full-screen flash.
    float2 cap=c-float2(star ? 0.001:0.012,-(star?0.289:0.255)*size);
    float glint=beam((t-(star?0.71:0.83))/0.149);
    col=overPremul(col,paint(ice,glint*(0.54*spot(cap*49.0)+0.76*spot(cap*float2(21.0,760.0)))));
    float bound=1.0-smoothstep(0.40,0.48,abs(p.y));
    return overPremul(backdrop,col*fade*bound);
}

// MARK: - Fine silver ink. Draw a softly shaded keyline before the polished nib.
vertex BrushVertOut silverVertex(uint vid [[vertex_id]], constant BrushVertexIn* verts [[buffer(0)]],
                                constant BrushUniforms& b [[buffer(1)]]) {
    BrushVertexIn v=verts[vid];
    float md=min(b.resolution.x,b.resolution.y);
    float halfW=max(0.57,v.halfWidth*0.67*b.scale*md);
    float extra=(b.passKind<0.5) ? max(2.0,b.scale*md*0.076) : 1.12;
    float2 layout=v.position+float2(v.strokeIndex<3.5 ? -0.073 : 0.073,0.0);
    float2 point=(b.centerOffset+layout*b.scale)*md+v.normal*v.side*(halfW+extra);
    if (b.passKind<0.5) point.y+=0.53*halfW;
    BrushVertOut o;
    o.position=float4(point/b.resolution*float2(2.0,-2.0),0,1);
    o.progress=v.progress;
    o.side=v.side*(halfW+extra);
    o.halfWidth=halfW;
    o.strokeIndex=v.strokeIndex;
    return o;
}

fragment float4 silverFragment(BrushVertOut in [[stage_in]],constant BrushUniforms& b [[buffer(1)]]) {
    float tail=b.writeProgress-in.progress;
    float reveal=smoothstep(-0.0004,0.0024,tail);
    float distance=abs(in.side)-in.halfWidth;
    float alpha=b.alpha*reveal;
    if(b.passKind<0.5) {
        float shade=beam(max(0.0,distance)/(0.7+in.halfWidth*1.31));
        return paint(float3(0.024,0.044,0.143),0.44*alpha*shade);
    }
    float3 ink=mix(float3(0.73,0.85,1.0),float3(0.985,0.975,1.0),
                   0.56+0.44*cos(5.0*in.progress-2.0*b.time));
    ink+=0.22*beam(tail*26.0)*b.penActive;
    return paint(ink,alpha*(1.0-smoothstep(-0.66,0.66,distance)));
}

fragment float4 silverNib(NibVertOut in [[stage_in]]) {
    float d=length(in.localUV);
    return paint(mix(float3(1),float3(0.51,0.83,1),smoothstep(0.0,0.48,d)),
                 (beam(d*6.2)+0.46*beam(d*2.5))*in.alpha);
}
"""#
}
