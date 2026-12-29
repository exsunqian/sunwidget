// Snow catch | procedural animation of the emperor penguin chick
// Usage: see render.sh. No external geometry, textures or images.
#include <algorithm>
#include <cmath>
#include <vector>
#include <cstdlib>
#include <cstdio>
#include <cstdint>
#include <zlib.h>
using namespace std;
using F=float;
constexpr F pi=3.14159265f;
F sq(F a){return a*a;}
F sat(F x){return max(0.f,min(1.f,x));}
F smooth(F a,F b,F x){x=sat((x-a)/(b-a));return x*x*(3-2*x);}
F bell(F x,F y){return expf(-x*x-y*y);}
struct V{
    F x,y,z;
    V(F x=0,F y=0,F z=0):x(x),y(y),z(z){}
    V operator+(V b)const{return {x+b.x,y+b.y,z+b.z};}
    V operator-(V b)const{return {x-b.x,y-b.y,z-b.z};}
    V operator*(F a)const{return {x*a,y*a,z*a};}
    V operator*(V b)const{return {x*b.x,y*b.y,z*b.z};}
    V operator/(F a)const{return *this*(1/a);}
    F dot(V b)const{return x*b.x+y*b.y+z*b.z;}
    V cross(V b)const{return {y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x};}
    F len()const{return sqrtf(dot(*this));}
    V unit()const{return *this/(len()+1e-9f);}
    V rx(F a)const{return {x,y*cosf(a)-z*sinf(a),z*cosf(a)+y*sinf(a)};}
    V ry(F a)const{return {x*cosf(a)+z*sinf(a),y,z*cosf(a)-x*sinf(a)};}
    V rz(F a)const{return {x*cosf(a)-y*sinf(a),y*cosf(a)+x*sinf(a),z};}
};
V mix(V a,V b,F t){return a+(b-a)*sat(t);}
V bez(V a,V b,V c,F t){return mix(mix(a,b,t),mix(b,c,t),t);}
struct RNG{
    uint32_t s;
    F r(){s^=s<<13;s^=s>>17;s^=s<<5;return F(s>>8)*(1.f/16777216);}
    F n(){return r()*2-1;}
    V noise(){return V(n(),n(),n());}
};
struct Point{V p,c;};
int N,S,AA;
F K;
vector<float> depth;
vector<V> pix;
inline void put(int x,int y,F z,V c){
    if(unsigned(x)>=N||unsigned(y)>=N)return;
    int k=y*N+x;
    if(z>depth[k]){depth[k]=z;pix[k]=c;}
}
void tri(Point a,Point b,Point c){
    V d=b.p-a.p,e=c.p-a.p;
    F det=d.x*e.y-e.x*d.y;
    if(fabsf(det)<.0001f)return;
    F scale=1/(det*K);
    int y0=floorf(min({a.p.y,b.p.y,c.p.y})*K),y1=ceilf(max({a.p.y,b.p.y,c.p.y})*K);
    int x0=floorf(min({a.p.x,b.p.x,c.p.x})*K),x1=ceilf(max({a.p.x,b.p.x,c.p.x})*K);
    for(int y=y0;y<=y1;y++)for(int x=x0;x<=x1;x++){
        F px=x+.5f-a.p.x*K,py=y+.5f-a.p.y*K;
        F u=(px*e.y-py*e.x)*scale,v=(py*d.x-px*d.y)*scale;
        if(u>=-.0001f&&v>=-.0001f&&u+v<=1.0001f)
            put(x,y,a.p.z+u*d.z+v*e.z,a.c+(b.c-a.c)*u+(c.c-a.c)*v);
    }
}
// A tapered stroke in winding order, z-tested against the solid and other fibres.
void strand(V a,V b,F w,F end,V c,V tip){
    V d=b-a;
    int count=1+int(max(fabsf(d.x),fabsf(d.y))*K*1.3f);
    for(int j=0;j<=count;j++){
        F t=F(j)/count; V p=a+d*t; F x=p.x*K,y=p.y*K,r=max(.56f,K*(w+(end-w)*t)*.5f);
        V col=mix(c,tip,t);
        if(r<.73f){put(int(x),int(y),p.z,col);continue;}
        for(int iy=int(y-r);iy<=int(y+r);iy++)for(int ix=int(x-r);ix<=int(x+r);ix++)
            if(sq(ix+.5f-x)+sq(iy+.5f-y)<=r*r)put(ix,iy,p.z,col);
    }
}
V light(V base,V n,F ao=1,F nap=1){
    F key=n.dot(V(-.49,-.74,.47)), rim=sat(n.dot(V(.80,-.41,-.44)));
    F edge=sq(1-sat(n.z)),warm=sat(.48f+key*.57f);
    V diffuse=base*(V(.49,.54,.65)+V(.60,.505,.379)*warm+V(.106,.092,.080)*sat(n.y));
    return (diffuse+V(15,16,20)*sq(sat(key))+(V(132,174,209)*(.44f*edge*sat(-n.x+.3f))+V(247,197,142)*(sq(rim)*.96f+edge*.18f))*nap)*ao;
}
struct Surface{
    V p,n,c,comb;
    F hair;
};
// Seconds within one four-second loop. All geometry is posed before rasterization.
// Model units are independent of the image resolution. The ground is y = 875.
F pulse(F t,F center,F width){return expf(-sq((t-center)/width));}
F ramp(F t,F a,F b,F c,F d){return smooth(a,b,t)*smooth(d,c,t);}
struct Pose{
    F t,air,phase,lift,compress,pitch,reach,blink,sweep,curl,lag,roll,bodyX,breath;
    Pose(F t=0):t(t){
        phase=sat((t-1.44f)/.48f);
        air=4*phase*(1-phase);
        lift=air*131;
        // Tuck the haunches before pushing off. The feet remain planted.
        F dip=ramp(t,1.00,1.295,1.295,1.48);
        F land=ramp(t,1.90,2.044,2.044,2.29);
        compress=76*dip+84*land-13*pulse(t,2.33,.115f)+9*pulse(t,2.51,.14f);
        breath=4*sinf(.5f*pi*t)+2*sinf(pi*t);
        reach=ramp(t,.21,.89,1.08,1.37)+.72f*ramp(t,1.32,1.61,1.80,2.05);
        F shake=ramp(t,2.67,2.92,2.92,3.09)-.61f*pulse(t,3.16,.098f)+.19f*pulse(t,3.32,.12f);
        pitch=-.34f*reach+.13f*dip+.20f*land-.095f*pulse(t,2.4,.18f)
              +.44f*shake+.032f*sinf(2*pi*t);
        blink=max({pulse(t,.202f,.054f),pulse(t,2.027f,.064f),pulse(t,2.935f,.080f)});
        sweep=.083f*(1-cosf(pi*t))+.24f*dip+1.06f*pulse(t,1.51,.146f)
             +.93f*pulse(t,1.91,.138f)+.26f*pulse(t,2.3,.17f)+.16f*pulse(t,2.99,.13f);
        lag=.12f*sinf(2*pi*(t-1.46f)/.42f)*ramp(t,1.24,1.41,2.0,2.4);
        curl=air*(.35f-.13f*phase);
        roll=.055f*dip-.055f*air+.025f*land;
        bodyX=-17*dip+12*air-6*land+3*sinf(pi*t);
    }
    V torso(V p)const{
        F w=smooth(842,385,p.y),bulge=smooth(829,666,p.y)*smooth(415,622,p.y);
        F c=compress+breath;
        V a(471,799,0);
        p=a+(p-a).rz(roll*w);
        p.x+=w*bodyX+(p.x-470)*bulge*c*.0011f;
        p.z+=bulge*c*.14f;
        p.y+=c*w-lift;
        return p;
    }
    V head(V p)const{
        V neck(527,309,37);
        return torso(neck)+(p-neck).rz(pitch+roll)+V(0,-12*reach,0);
    }
    V body(V p)const{
        if(p.y<295)return head(p);
        if(p.y>445)return torso(p);
        return mix(torso(p),head(p),smooth(445,295,p.y));
    }
    F angle(int side)const{return -side*(sweep*(side==1?.96f:1.f)+lag*side*.32f);}
    V pivot(int side)const{return side<0?V(368,433,137):V(619,440,-56);}
    V wing(V p,int side)const{
        V a=pivot(side),d=p-a;
        F tip=sat(d.y/290.f);
        return body(a)+d.rx(-sweep*(side<0?.31f:.13f)*tip).rz(angle(side)-side*lag*tip);
    }
};
Pose pose;
enum Part{Body,NearWing,FarWing,Head,Feet,Scene};
Part part=Scene;
const F span=1190, xOrigin=-95, topY=-194;
V project(V p){return (p-V(xOrigin,topY,0))*(1000.f/span);}
V posed(V p){
    switch(part){
        case Body:return pose.body(p);
        case NearWing:return pose.wing(p,-1);
        case FarWing:return pose.wing(p,1);
        case Head:return pose.head(p);
        case Feet:return p-V(0,pose.lift,0);
        default:return p;
    }
}
void applyPose(Surface& s){
    F angle=0;
    if(part==Body) angle=pose.pitch*smooth(445,295,s.p.y)+pose.roll*smooth(842,385,s.p.y);
    if(part==Head) angle=pose.pitch+pose.roll;
    if(part==NearWing||part==FarWing){
        int side=part==NearWing?-1:1;
        angle=pose.angle(side);
        V normal=s.n.rz(angle);
        s.c=s.c*clamp(1.f+.31f*(normal.dot(V(-.6f,-.72f,.34f))-s.n.dot(V(-.6f,-.72f,.34f))),.70f,1.25f);
    }
    s.n=s.n.rz(angle);s.comb=s.comb.rz(angle);
    s.p=project(posed(s.p));s.hair*=1000.f/span;
}

template<class Fn>void shell(Fn f,int roots,int seed=11,int h=120){
    int w=2*h;vector<Point> row(w+1),old(w+1);
    for(int y=0;y<=h;y++){
        F lat=(F(y)/h-.5f)*pi;
        for(int x=0;x<=w;x++){
            F lon=(F(x)/w-.5f)*2*pi;
            Surface s=f(V(sinf(lon)*cosf(lat),sinf(lat),cosf(lon)*cosf(lat)));
            applyPose(s);row[x]={s.p,s.c*(s.hair>0?.79f:1.f)};
            if(y&&x){tri(old[x-1],old[x],row[x]);tri(row[x],row[x-1],old[x-1]);}
        }
        old.swap(row);
    }
    RNG rng{uint32_t(seed*374761393u)};
    for(int i=0;i<roots;i++){
        F y=rng.n(),a=2*pi*rng.r(),r=sqrtf(max(0.f,1-y*y));
        V u(sinf(a)*r,y,cosf(a)*r);
        Surface s=f(u);applyPose(s);
        V j=rng.noise(),j2=rng.noise();
        F length=s.hair*(.56f+.78f*rng.r()+.65f*powf(rng.r(),19));
        F value=.99f+.085f*rng.n()+.06f*rng.n(),width=.63f+.42f*rng.r();
        if(s.n.z<-.37f||s.hair<.05f)continue;
        V flow=s.comb-s.n*s.comb.dot(s.n);
        F wave=sinf(39*u.x+6*sinf(9*u.y)+11*u.z)*cosf(46*u.y+5*u.z);
        V dir=(flow+V(.175f*wave,0,0)+j*.23f).unit();
        V mid=s.p+(s.n*.53f+dir*.39f+j2*.12f)*length;
        V top=s.p+(s.n*.55f+dir*.87f+j*.15f)*length;
        V col=s.c*(value+.042f*wave);
        strand(s.p,mid,width,width*.83f,col*.81f,col);
        strand(mid,top,width*.83f,.16f,col,col*1.061f+V(3,3,4));
    }
}
struct Basis{
    V x,y,z;
    Basis(F pitch=0,F yaw=0,F roll=0){
        auto rot=[&](V a){return a.rx(pitch).ry(yaw).rz(roll);};
        x=rot({1,0,0});y=rot({0,1,0});z=rot({0,0,1});
    }
    V operator()(V a)const{return x*a.x+y*a.y+z*a.z;}
};
V normal(V u,V r){return V(u.x/r.x,u.y/r.y,u.z/r.z).unit();}
void ball(V center,V radii,V color,Basis b={},F gloss=0,F ao=1){
    shell([&](V u){
        V n=b(normal(u,radii));V c=light(color,n,ao,.28f);
        if(gloss>0)c=c+V(1,.95,.88)*(gloss*powf(sat(n.dot(V(-.32,-.44,.839))),18));
        return Surface{center+b(u*radii),n,c,{},0};
    },0,11,38);
}
void arc(V a,V b,V c,F width,V col,F end=.4f){
    V p=a;
    for(int i=1;i<=44;i++){
        F t=F(i)/44;V q=bez(a,b,c,t);
        strand(project(posed(p)),project(posed(q)),width*(1-t)+end*t,width*(1-t)+end*t,col,col);
        p=q;
    }
}
// Body profile: horizontal radius, height in the frame, forward lean.
// Adjacent rings share a continuous tangent (Catmull-Rom interpolation).

V spline(V a,V b,V c,V d,F t){
    return b+(c-a+((a*2-b*5+c*4-d)+(b*3-a-c*3+d)*t)*t)*(.5f*t);
}
V profile(F t){
    static const V rings[]={
        {-68,110,546},{0,97,546},{68,110,546},{121,147,548},
        {151,200,551},{159,251,548},{151,302,542},{136,345,530},
        {140,374,515},{159,409,499},{187,459,480},{210,526,464},
        {222,602,457},{219,679,457},{199,751,462},{160,795,468},
        {113,828,473},{56,839,477},{0,842,479},{-56,839,479}};
    t=clamp(t,0.f,16.99999f);
    int i=int(t);return spline(rings[i],rings[i+1],rings[i+2],rings[i+3],t-i);
}
F smoothNoise(F x,F y,F z){
    auto hash=[](int a,int b,int c){
        uint32_t h=uint32_t(a)*15485863u ^ uint32_t(b)*7334147u ^ uint32_t(c)*19349663u;
        h=(h^(h>>16))*0x7feb352du;h=(h^(h>>15))*0x846ca68bu;return (h^(h>>16))*(2.f/4294967296.f)-1;
    };
    int a=floorf(x),b=floorf(y),c=floorf(z);
    F u=smooth(0,1,x-a),v=smooth(0,1,y-b),w=smooth(0,1,z-c);
    auto lerp=[](F l,F h,F t){return l+(h-l)*t;};
    auto plane=[&](int k){return lerp(lerp(hash(a,b,k),hash(a+1,b,k),u),lerp(hash(a,b+1,k),hash(a+1,b+1,k),u),v);};
    return lerp(plane(c),plane(c+1),w);
}
F noise(V p){return smoothNoise(p.x,p.y,p.z);}
const F yaw=1.071f;
V key=V(-.60f,-.72f,.34f).unit();
V sun=V(-.85f,-.49f,-.22f).unit();
V skyFill=V(.84,-.54,.51).unit();
V polarLight(V c,V n,F ao,F fibers=1){
    F k=sat(.51f+.54f*n.dot(key)), f=sat(n.dot(skyFill)), rim=sat(n.dot(sun));
    F ed=powf(1-sat(n.z),3);
    V col=c*(V(.447,.505,.604)+V(.68,.622,.52)*k+V(.16,.15,.14)*f+V(.125,.128,.128)*sat(n.y));
    col=col+(V(7,9,13)*sq(k)+V(5,9,12)*sq(f))*(.5f+fibers*.5f);
    V glint=V(235,221,191)*(powf(rim,5)*.52f)+V(107,149,186)*(.33f*ed*sat(n.x+.15f));
    return (col+glint*fibers)*ao;
}
F phiOf(F a){return atan2f(sinf(a),cosf(a));}
V look(V p){
    V axis(533,298,0);
    return axis+(p-axis).rz(-.151f*smooth(397,293,p.y));
}
V pos(F theta,F t){
    V row=profile(t);
    F y=row.y,r=row.x,ang=theta+.53f;
    F body=smooth(335,475,y);
    F front=cosf(theta-.6f);
    // Front of the breast, side of the haunch, folds below the chin.
    F breast=front*sat(front)*body;
    r+=breast*(13*bell(0,(y-593)/126)+11*bell(0,(y-768)/72));
    r-=8*bell(0,(y-367-7*sinf(3*ang))/12)*sat(.45f+.75f*front);
    r+=4*bell(0,(y-347-5*sinf(3*ang))/12);
    F z=(row.z-470)*.49f;
    return look(V(row.z+r*sinf(theta),y,z+r*cosf(theta)*(.984f-.073f*body)));
}
V surfaceAt(F theta,F y){
    F a=0,b=17;
    for(int i=0;i<16;i++){F t=(a+b)*.5f;if(profile(t).y<y)a=t;else b=t;}
    return pos(theta,(a+b)*.5f);
}
Surface down(V u){
    F t=(asinf(clamp(u.y,-1.f,1.f))/pi+.5f)*17,theta=atan2f(u.x,u.z);
    V p=pos(theta,t);
    V along=(pos(theta,t+.015f)-pos(theta,t-.015f)).unit();
    V across=V(cosf(theta),0,-sinf(theta)).rz(-.151f*smooth(397,293,profile(t).y));
    V n=across.cross(along).unit();
    F y=profile(t).y,phi=phiOf(theta-yaw),a=fabsf(phi);
    // The black cap wraps underneath the white auricular patches.
    F body=smooth(337,382,y-11*cosf(theta-yaw)-7*sinf(theta*3)-noise(p*.06f)*7);
    F ice=smooth(.08f,.96f,cosf(theta-.75f));
    F flecks=noise(p*.067f),whorl=noise(p*.024f),fine=noise(p*.17f);
    F w=whorl*2+flecks*1.45f+fine*.72f;
    F upper=187+35*sq(a-1.065f)+48*bell(a/.34f,0)+4*sinf(7*a);
    F lower=327-26*sq(a-1.46f)+14*bell((a-.19f)/.30f,0);
    F margin=min(min(y-upper,lower-y),113*(1.915f-a)-.011f*sq(y-257));
    F cheek=smooth(-5,4,margin+w);
    V crown=mix(V(23,25,30),V(11,12,15),smooth(108,261,y));
    V white=mix(V(245,242,233),V(232,231,224),sat((y-214)/127));
    V c=mix(crown,white,cheek);
    V grey=mix(V(105,113,121),V(201,202,199),ice*(.68f+.29f*smooth(425,678,y)));
    grey=grey*(.99f+.066f*whorl+.061f*flecks+.056f*fine);
    c=mix(c,grey,body);
    F socket=bell((a-.834f)/.167f,(y-231)/22);
    F bill=bell(a/.27f,(y-256)/24);
    c=mix(c,V(21,22,24),smooth(.38,.89,socket)*(1-pose.blink));
    F ao=1-.23f*socket-.49f*bill;
    ao*=1-.265f*bell(0,(y-373-8*cosf(theta-yaw)-6*sinf(theta*3))/22)*sat(.61f+.47f*cosf(theta-yaw));
    ao*=1-.20f*bell(0,(y-412)/73);
    ao*=1-.53f*smooth(716,862,y);
    ao*=1-.54f*(1-smooth(.02f,.61f,pose.sweep))*bell((p.x-344+.41f*(y-494))/54,(y-583)/133)*body*sat(n.z*4);
    F len=(1-body)*(6.6f-2.6f*cheek-2.5f*socket)+body*(19+whorl*6.1f+flecks*4.6f);
    F groom=body*(.09f+.74f*whorl+.28f*flecks)+.5f*(1-body)*sinf(phi);
    V dir=along*(.7f+.12f*flecks)+across*groom;
    n=(n+across*(body*.07f*flecks)+along*(body*.12f*fine)).unit();
    p=p+n*(w*(.15f+body*.88f));
    return {p,n,polarLight(c,n,ao),dir,len};
}
void flipper(int side){
    bool near=side<0;
    // Sweep each flipper from a rounded shoulder through a tapered wrist.
    auto axis=[&](F t){
        if(near)return bez({368,433,137},{311,511,222},{223,736,133},t);
        return bez({619,440,-56},{675,540,-36},{777,680,-56},t);
    };
    auto sweep=[&](F t,F a){
        V c=axis(t);
        V d=(axis(t+.001f)-axis(t-.001f)).unit();
        V across=V(d.y,-d.x,0).unit();
        V out=across.cross(d);
        F profile=powf(sat(sinf(t*pi)),.54f)*(1.39f-.85f*t);
        return c+across*((near?58:48)*sinf(a)*profile)+out*(32*cosf(a)*profile);
    };
    shell([&](V u){
        F t=clamp(.5f*(1+u.y),.001f,.999f),a=atan2f(u.x,u.z);
        V p=sweep(t,a);
        V d=(sweep(t+.0008f,a)-sweep(t-.0008f,a)).unit();
        V n=(sweep(t,a+.003f)-sweep(t,a-.003f)).cross(d).unit();
        V c=mix(V(111,117,126),V(69,75,81),smooth(.2,.98,t));
        F border=smooth(.69,.99,sinf(a)*side);
        c=mix(c,V(195,198,197),border*.65f);
        c=c*(.97f+.067f*noise(p*.043f)+.065f*noise(p*.1f));
        F ao=near?.92f:.78f;
        return Surface{p,n,polarLight(c,n,ao),d,13-6*t};
    },144000,side+253,93);
}
void gaze(){
    for(int sign:{-1,1}){
        F th=yaw+sign*.834f;
        V o=surfaceAt(th,231);
        Basis B(-.065f,th,-.15f);
        o=o+B({0,0,1.9f});
        // Fine charcoal orbital skin and the ridge of the upper eyelid.
        F open=max(.055f,1.f-pose.blink);
        ball(o-B({0,0,1}),{18.4f,14.6f*open,4.6f},V(28,26,26),B,3,.77f);
        arc(o+B({-17,1,2}),o+B({-2,6-29*open,6}),o+B({17,-1,2}),3.1f,V(24,23,23),.9f);
        V r(15.7f,12.5f*open,6.1f);
        shell([&](V u){
            V n=B(normal(u,r)),p=o+B(u*r);
            F a=hypotf(u.x-.05f,u.y+.04f);
            V c=mix(V(8,8,10),V(52,35,23),sat(u.y*.76f+.23f));
            c=mix(c,V(5,6,8),max(smooth(.77f,.93f,a),smooth(.72f,.61f,a)));
            c=c+V(45,57,71)*smooth(-.08f,-.42f,n.y+.09f*sinf(n.x*7))*smooth(0,.81f,n.z);
            c=c+V(255,255,253)*bell((n.x+.244f)/.145f,(n.y+.363f)/.137f)*sat(n.z*4);
            c=c+V(124,156,183)*bell((n.x-.07f)/.135f,(n.y+.34f)/.08f);
            c=c+V(66,73,83)*sq(1-sat(n.z));
            return Surface{p,n,c,{},0};
        },0,1,67);
        if(sign<0&&open>.5f){
            ball(o+B({-5,-6*open,5.35f}),{1.84f,1.28f,.84f},V(247,249,253),B);
            ball(o+B({-1.8f,-6.5f*open,5.7f}),{.69f,.56f,.43f},V(208,219,231),B);
        }
    }
}
void bill(){
    V root=surfaceAt(yaw,250);Basis b(-.038f,yaw,-.151f);
    auto section=[&](F t,F angle){
        F nose=sqrtf(sat((1-t)*4));
        F width=(34-21*t)*nose,base=5+2*t+11*t*t;
        F h=(sinf(angle)>0?14.f:27.f)*(1-.63f*t)*nose;
        return root+b({cosf(angle)*width,base+h*sinf(angle),-24+113*t});
    };
    shell([&](V u){
        F t=clamp(.5f*(u.y+1),.0001f,.9999f),a=atan2f(u.x,u.z);
        V p=section(t,a);
        V normal=(section(t,a+.003)-section(t,a-.003)).cross(section(t+.0001,a)-section(t-.0001,a)).unit();
        F nostril=bell((t-.401f)/.081f,(sinf(a)+.54f)/.12f);
        F seam=smooth(.118f,.018f,fabsf(sinf(a)+.04f-.1f*sinf(pi*t)));
        F spec=powf(sat(normal.dot(V(-.54,-.61,.58))),12);
        V c=polarLight(mix(V(32,33,37),V(14,15,18),t),normal,.98,.18);
        c=c+V(74,75,74)*spec+V(26,26,26)*noise(p*.75f)*.26f;
        c=mix(c,V(0,0,0),nostril*.99f);
        c=mix(c,mix(V(170,127,112),V(7,8,9),smooth(.10,.59,t)),seam);
        return Surface{p,normal,c,{},0};
    },0,1,112);
}
void foot(int sign){
    V o=sign<0?V(385,823,54):V(546,817,13);
    F yawFoot=sign<0?.215f:.88f;
    Basis b(-.185f-pose.curl*(sign<0?1.f:.76f),yawFoot+sign*.16f*pose.air,0);
    ball(o,{52,38,65},V(17,20,24),b);
    auto fan=[&](F t,F a){
        F w=(31+41*t)*sqrtf(sat(14*(1-t)));
        F y=29*t-8*t*t;
        F h=(20-13*t)*sqrtf(sat(12*(1-t)));
        F notch=11*sq(sinf(cosf(a)*pi*1.31f))*sq(t);
        return o+b({cosf(a)*w,y+h*sinf(a),-9+139*t-notch});
    };
    shell([&](V u){
        F a=atan2f(u.x,u.z),t=.5f*(u.y+1);
        V p=fan(t,a);
        V n=(fan(t,a+.002f)-fan(t,a-.002f)).cross(fan(t+.0002f,a)-fan(t-.0002f,a)).unit();
        V c=polarLight(V(41,44,51),n,.51f+.35f*t,.2);
        return Surface{p,n,c,{},0};
    },0,1,102);
    for(int i=-1;i<=1;i++){
        F len=152-abs(i)*12;
        auto toe=[&](F t,F a){
            F radius=(17-7*t+1.6f*cosf(25*t))*sqrtf(sat((1-t)*9));
            F curve=15*t+5*t*t-4*sinf(3*pi*t);
            return o+b({i*(19+37*t)+radius*cosf(a),curve+radius*.69f*sinf(a),len*t});
        };
        shell([&](V u){
            F t=(u.y+1)*.49999f,a=atan2f(u.x,u.z);
            V p=toe(t,a);
            V n=(toe(t,a+.006f)-toe(t,a-.006f)).cross(toe(t+.0008f,a)-toe(t-.0008f,a)).unit();
            V c=polarLight(V(41,42,46),n,.47f+.42f*t,.18);
            c=c*(.92f+.105f*noise(p*.56f)-.13f*powf(sat(cosf(t*69)),4));
            return Surface{p,n,c,{},0};
        },0,4,82);
        V tip=toe(.932f,pi*1.5f);
        arc(tip,tip+b({0,-1,17}),tip+b({i*2.f,13,25}),9,V(22,23,28),1);
        arc(tip+b({-1,-1,2}),tip+b({-1,-4,15}),tip+b({0,7,22}),2.6,V(56,55,57),.2);
    }
}
void savePNG(const char*name,vector<unsigned char>&bytes,int w,int h){
    FILE*f=fopen(name,"wb"); if(!f){perror(name);exit(1);}
    auto integer=[f](uint32_t n){for(int i=3;i>=0;i--)fputc((n>>(i*8))&255,f);};
    auto block=[&](const char* tag,const unsigned char* data,unsigned int n){
        integer(n);fwrite(tag,1,4,f);
        uLong crc=crc32(0,(const Bytef*)tag,4);
        if(n){fwrite(data,1,n,f);crc=crc32(crc,data,n);}integer(crc);
    };
    fwrite("\211PNG\r\n\032\n",1,8,f);
    unsigned char ihdr[]={0,0,(unsigned char)(w>>8),(unsigned char)w,0,0,(unsigned char)(h>>8),(unsigned char)h,8,6,0,0,0};
    block("IHDR",ihdr,13);
    uLongf size=compressBound(bytes.size());vector<unsigned char> z(size);
    compress2(z.data(),&size,bytes.data(),bytes.size(),6);
    block("IDAT",z.data(),size);block("IEND",nullptr,0);fclose(f);
}
V backdrop(F x,F y){
    V bg=mix(V(84,132,169),V(216,228,237),smooth(-80,690,y));
    bg=mix(bg,V(255,232,195),bell((x-15)/710,(y-382)/355)*.99f);
    F mist=noise({x*.004f,y*.012f,23}), drifts=noise({x*.009f,y*.023f,3});
    bg=bg+V(6,5,4)*mist;
    F horizon=606+52*sinf(x*.007)+mist*12;
    bg=mix(bg,V(151,181,206),smooth(horizon-67,horizon+67,y)*.69f);
    bg=mix(bg,V(246,248,250),smooth(633,784,y+mist*32+drifts*8)*.74f);
    bg=mix(bg,V(209,227,245),smooth(838,1024,y+mist*26+drifts*6));
    F granular=noise({x*.27f,y*.61f,60})+.55f*noise({x*.87f,y*.92f,7});
    F t=bell(0,(y-883)/61);
    F shade=.21f*bell((x-610)/371,(y-864)/43)+.41f*bell((x-483)/199,(y-863)/24)
             +.46f*bell((x-420)/75,(y-873)/10)+.43f*bell((x-638)/72,(y-862)/12);
    F air=pose.air;
    shade=shade*(1-.91f*smooth(0,.55f,air))+.22f*air*bell((x-500)/279,(y-870)/51);
    V snow=mix(bg,V(49,82,122),shade);
    snow=snow+V(1,1,1)*(t*(granular*9+drifts*5+smooth(.67,1.0,granular)*21));
    return snow;
}
void resolve(const char* name,bool cut){
    vector<unsigned char> data;data.reserve((4*S+1)*S);
    for(int y=0;y<S;y++){
        data.push_back(0);
        for(int x=0;x<S;x++){
            V col;int cnt=0;
            for(int yy=y*AA;yy<(y+1)*AA;yy++)for(int xx=x*AA;xx<(x+1)*AA;xx++){
                int k=yy*N+xx;
                if(depth[k]>-9999){cnt++;col=col+pix[k];}
            }
            F alpha=F(cnt)/(AA*AA);
            col=col/max(1,cnt);
            if(!cut)col=mix(backdrop(xOrigin+(x+.5f)*span/S,topY+(y+.5f)*span/S),col,alpha);
            for(F v:{col.x,col.y,col.z})data.push_back((unsigned char)clamp(v+.5f,0.f,255.f));
            data.push_back((unsigned char)(cut?alpha*255+.5:255));
        }
    }
    savePNG(name,data,S,S);
}
V crystal(F t){
    // Contact is defined in bill coordinates, not screen coordinates.
    V tip=surfaceAt(yaw,250)+Basis(-.038f,yaw,-.151f)({0,-13,76});
    if(t<1.68f){
        F q=t/1.68f;
        V p=bez({955,-275,220},{716,66,220},Pose(1.68f).head(tip),q);
        p.x+=69*sinf(q*3*pi)*sinf(pi*q);p.y+=20*sinf(4*pi*q)*sinf(pi*q);
        return p;
    }
    return Pose(t).head(tip);
}
void snowflake(){
    V p=crystal(pose.t);
    F rot=.92f*min(pose.t,1.68f)+pose.pitch;
    F radius=23;
    if(pose.t>2.86f){
        F t=pose.t-2.86f;
        p=crystal(2.86f)+V(300*t,-270*t+650*t*t,0);
        radius*=1-smooth(.31f,.76f,t);rot+=5*t;
    }
    if(radius<.1f)return;
    p.z=450;
    auto thread=[](V a,V b,F size){
        V c(255,255,255);
        strand(project(a),project(b),size,size*.72f,c,c);
    };
    for(int i=0;i<6;i++){
        F a=i*pi/3+rot;
        V d=V(0,-radius,0).rz(a);
        thread(p,p+d,radius*.15f);
        for(int side:{-1,1})thread(p+d*.54f,p+d*.54f+d.rz(side*.91f)*.424f,radius*.123f);
        thread(p+d*.34f,p+d.rz(pi/3)*.34f,radius*.078f);
    }
}
void scene(){
    RNG r{61431};
    for(int i=0;i<130;i++){
        F a=r.r(),b=r.r(),size=r.r();F q=fmodf(b+pose.t*.25f,1.f);
        F x=xOrigin+span*a+36*sinf(2*pi*q+33*a),y=topY-16+q*(span+45);
        V p=project({x,y,-440});
        V c=mix({176,201,223},{255,255,255},.46f+.53f*size);
        strand(p,p+V(0,1,0),.74f+2.38f*size,1,c,c);
    }
    // Powder follows short parabolas on impact.
    for(int i=0;i<164;i++){
        F t=pose.t-1.92f-r.r()*.104f;
        F side=r.n()>0?1:-1;
        F velocity=70+305*r.r(),vy=52+310*r.r();
        F y=866-vy*t+778*t*t;
        F x=490+side*(127+56*r.r()+t*velocity);
        if(t<0||y>875){r.r();continue;}
        F size=1+5*r.r();
        V p=project({x,y,310});
        strand(p,p+V(0,1,0),size,size*.6f,{251,253,255},{220,240,255});
    }
    snowflake();
}
int main(int argc,char**argv){
    if(argc<5)return 1;
    S=atoi(argv[1]);int f=atoi(argv[2]);pose=Pose(f/1000.f);
    if(S<64||S>1600)return 2;
    int quality=atoi(argv[4]);
    AA=quality?3:2; N=S*AA;K=N*.001f;
    depth.assign(N*N,-10000);pix.resize(N*N);
    part=Feet;foot(-1);foot(1);
    part=Body;shell(down,quality?810000:132000,27,quality?210:98);
    part=NearWing;flipper(-1);part=FarWing;flipper(1);
    part=Head;gaze();bill();
    if(argc>5)resolve(argv[5],true);
    part=Scene;scene();
    resolve(argv[3],false);
}
