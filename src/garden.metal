#include <metal_stdlib>
using namespace metal;
constant float2 size=float2(1000,720);
constexpr sampler linearSampler(coord::normalized,address::clamp_to_edge,filter::linear);
struct Params{float4 clockData,garden,controls,display;};
float mod(float a,float b){return a-b*floor(a/b);}
float2 mod(float2 a,float2 b){return a-b*floor(a/b);}
float2 mod(float2 a,float b){return mod(a,float2(b));}
float hash(float2 p){
 float3 q=fract(p.xyx*float3(.1031,.1030,.0973));
 q+=dot(q,q.yzx+33.33);
 return fract((q.x+q.y)*q.z);
}
float valueNoise(float2 p){
 float2 f=fract(p),i=floor(p); f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+float2(1,0)),f.x),mix(hash(i+float2(0,1)),hash(i+1.),f.x),f.y);
}
float clouds(float2 p){
 return .52*valueNoise(p)+.28*valueNoise(p*2.13)+.14*valueNoise(p*4.61)+.06*valueNoise(p*9.);
}
float daylightBeam(float2 world,float time){
 return exp(-pow(abs((world.x-.47*world.y-272.-92.*sin(.12*time))/242.),2.))
        *(1.-.78*clamp(world.y/size.y,0.,1.));
}
float3 pondLighting(float3 color,float day,float gold,float sky){
 color*=mix(float3(.42,.61,.91),float3(1.),day);
 color*=mix(float3(1.),float3(1.29,1.03,.72),gold);
 return color+float3(.091,.025,.112)*4.*day*(1.-day)*(.42+sky);
}
float3 moonReflection(float2 world,float day){
 float moon=length(world-float2(384.,143.));
 return float3(.49,.72,.96)*(1.-day)*(.36*exp(-moon*.019)+.49*(1.-smoothstep(26.,34.,moon)));
}
struct PondStone {
 float2 center;
 float width;
 float height;
 float3 color;
};
PondStone pondStone(float2 cell){
 float width=22.+42.*hash(cell+11.);
 return {
  (cell+.5)*200.+(float2(hash(cell),hash(cell+4.))-.5)*60.,
  width,
  width*(.35+.35*hash(cell+28.)),
  mix(float3(.22,.28,.25),float3(.48,.43,.34),hash(cell+8.))
 };
}

float4 sampleLayer(texture2d<float> atlas,float2 p,float h){
 float2 uv=clamp(p/size,.002,.998);
 return atlas.sample(linearSampler,float2(uv.x,(uv.y+h)*.5));
}
#define layer(p,h) sampleLayer(atlas,p,h)
float oval(float2 p,float2 r){return 1.-smoothstep(.72,1.,length(p/r));}
// Damped height and velocity fields, advanced at a fixed 60 Hz.
// c^2 dt^2 / dx^2 = .32, below the 2D stability bound .5.
kernel void propagate(texture2d<float,access::read> src [[texture(0)]],
 texture2d<float,access::write> dst [[texture(1)]],
 texture2d<float,access::read> force [[texture(2)]],
 constant float& forceScale [[buffer(0)]],uint2 g [[thread_position_in_grid]]){
 uint2 hi=uint2(499,359);
 float2 hv=src.read(g).xy;
 uint2 a=max(g,uint2(1))-1,b=min(hi,g+1);
 float lap=src.read(uint2(a.x,g.y)).x+src.read(uint2(b.x,g.y)).x+
 src.read(uint2(g.x,a.y)).x+src.read(uint2(g.x,b.y)).x-4.*hv.x;
 float impulse=force.read(g).r*forceScale;
 float edge=smoothstep(0.,9.,float(min(min(g.x,g.y),min(hi.x-g.x,hi.y-g.y))));
 float v=(hv.y+.32*lap+impulse-.003*hv.x)*mix(.79,.97,edge);
 dst.write(float4((hv.x+v)*.998,v,0,1),g);
}
kernel void shiftWaves(texture2d<float,access::read> src [[texture(0)]],
 texture2d<float,access::write> dst [[texture(1)]],
 constant float2& offset [[buffer(0)]],uint2 g [[thread_position_in_grid]]){
 int2 source=int2(g)+int2(offset);
 float4 water=float4(0);
 if(all(source>=0)&&all(source<int2(src.get_width(),src.get_height())))water=src.read(uint2(source));
 dst.write(water,g);
}
struct RainSurface {
 float2 slope;
 float ring;
 float splash;
};
RainSurface rainSurface(float2 world,float time,float wet){
 RainSurface rain={float2(0),0.,0.};
 const float spacing=30.;
 float2 base=floor(world/spacing);
 float chance=wet*(.12+.83*wet);
 float reach=mix(11.,22.,wet);
 // Even with jitter, rings can only reach this cell and its immediate neighbors.
 for(int y=-1;y<=1;y++){
 for(int x=-1;x<=1;x++){
 float2 cell=base+float2(x,y);
 float clock=time*(.9+.6*hash(cell+19.))+hash(cell+7.);
 float age=fract(clock);
 if(age>.62)continue;
 float2 event=cell+floor(clock)*float2(13.17,37.31);
 float2 center=(cell+.5)*spacing+(float2(hash(event),hash(event+3.))-.5)*20.;
 float2 delta=world-center;
 if(dot(delta,delta)>=reach*reach||hash(event+71.)>=chance)continue;
 float radius=length(delta);
 float strength=mix(.38,.7,wet)+.3*hash(event+27.);
 float fade=1.-smoothstep(.12,.62,age);
 float front=1.+age/.62*(reach-2.5)*mix(.72,1.,strength);
 float offset=radius-front;
 float crest=1.-smoothstep(.2,1.45,abs(offset));
 float trough=1.-smoothstep(.2,1.25,abs(offset+1.7));
 float contact=(1.-smoothstep(.0,.09,age))*(1.-smoothstep(0.,3.2,radius));
 rain.slope+=delta/max(radius,.8)*strength*(fade*(crest-trough)*.45+contact*.85);
 rain.ring+=crest*fade*strength*smoothstep(0.,.035,age);
 float lift=clamp(age/.15,0.,1.);
 float splashSize=mix(.75,1.2,strength);
 float2 spray=float2(abs(delta.x)-lift*4.5*splashSize,delta.y+lift*(1.-lift)*15.*splashSize);
 rain.splash+=strength*(1.-lift)*oval(spray,float2(1.35,1.65)*splashSize);
 }}
 return rain;
}
kernel void pondScene(texture2d<float> atlas [[texture(0)]],texture2d<float> waves [[texture(1)]],
 texture2d<float,access::write> out [[texture(2)]],constant Params& params [[buffer(0)]],uint2 gid [[thread_position_in_grid]]){
 float4 clockData=params.clockData,garden=params.garden;
 float t=clockData.x;
 float2 uv=(float2(gid)+.5)/float2(out.get_width(),out.get_height()),p=uv*size;
 float2 world=p+params.display.yz,worldUV=world/size;
 float day=clockData.y,gold=clockData.z,wet=clockData.w;
 float spring=1.-step(.5,garden.x),fall=step(1.5,garden.x)*(1.-step(2.5,garden.x)),snow=step(2.5,garden.x);
 float grain=hash(floor(world*.5));
 // Travelling waves with different wavelengths, directions and phase velocities.
 float2 slope=float2(0);
 for(int i=0;i<10;i++){
 float k=float(i),a=k*2.4;
 float2 dir=float2(cos(a),sin(a));
 slope+=dir*sin(dot(world,dir)*(.019+.002*k*k)+t*(.54+.147*k)+dot(slope,dir)*.63)/(1.+.18*k);
 }

 float2 cellSize=2./size;
 float2 dx=float2(cellSize.x,0),dy=float2(0,cellSize.y);
 float2 grad=float2(waves.sample(linearSampler,uv+dx).r-waves.sample(linearSampler,uv-dx).r,
 waves.sample(linearSampler,uv+dy).r-waves.sample(linearSampler,uv-dy).r);
 float2 wave=waves.sample(linearSampler,uv).rg;
 float ring=min(.8,length(grad)*1.16+abs(wave.y)*.39)*params.controls.x;
 RainSurface rain={float2(0),0.,0.};
 if(wet>.01&&snow<.5)rain=rainSurface(world,t,wet);
 ring+=rain.ring*.24*params.controls.x;
 slope=(slope*(.24+.52*params.controls.z)+grad*3.2)*params.controls.x;
 float2 reflectionSlope=slope+rain.slope*params.controls.x;
 float2 q=p+slope*1.65;
 float2 ground=q+params.display.yz;
 float bed=clouds(ground*.009);
 float stones=valueNoise(ground*.024+bed*1.7);
 float moss=clouds(ground*.038);
 float home=1.-smoothstep(.51,1.18,length((worldUV-.5)*float2(.94,1.1)));
 float depth=mix(.3+.65*clouds(ground*.003),1.-smoothstep(.15,.78,length((worldUV-.5)*float2(.94,1.1))),home);
 float3 col=mix(float3(.063,.22,.185),float3(.012,.095,.121),depth);
 col+=float3(.108,.126,.091)*smoothstep(.39,.72,stones)*(.25+moss)*(1.-depth*.7);
 col+=float3(.056,.15,.054)*smoothstep(.54,.84,moss)*(1.-depth);
 PondStone rock=pondStone(floor(ground/200.));
 float2 rockUV=(ground-rock.center)/float2(rock.width,rock.width*.77);
 float rockMask=1.-smoothstep(.90,1.,length(rockUV));
 col=mix(col,rock.color*(.51-.12*rockUV.x-.10*rockUV.y+.21*moss),rockMask*.78);
 float canopy=clouds(ground*.012+float2(t*.035,t*-.018));
 float sky=clouds((ground+reflectionSlope*4.)*.018+float2(.04*t,.02*t));
 float beam=daylightBeam(world,t);
 float sun=params.controls.y*beam*smoothstep(.26,.75,canopy)*1.65;
 float caustic=pow(max(0.,1.-abs(slope.x*.41+slope.y*.24)),5.);
 float3 shine=mix(float3(.48,1.,.95),float3(1.,.79,.34),gold);
 col+=shine*(.04+.22*sun)*caustic*(.18+bed);
 // Blurred displaced silhouettes on the bed.
 float shade=0.;
 for(int i=0;i<5;i++){
 float2 off=float2(cos(float(i)*2.51),sin(float(i)*2.51))*5.;
 shade+=layer(q-float2(16,24)+off*1.6,0.).a*.071
       +layer(q-float2(8,13)+off*1.8,1.).a*.104;
 }
 col*=1.-shade;
 float4 fish=layer(q,0.);
 col=mix(col,fish.rgb*(.74+.32*sun+.14*caustic),fish.a);
 float mirror=smoothstep(.42,.85,sky)*(.12+.81*sun);
 float glitter=smoothstep(1.21,1.91,dot(reflectionSlope,float2(.62,.53)))*(.14+sun);
 col+=shine*((mirror*.49+glitter*.64)*(1.-.72*fish.a)+ring*.58);
 col*=.78+.36*canopy;
 col+=shine*sun*(.08+.19*sky);

 // Rippled reflection of hanging branches and drifting clouds.
 float canopyMask=((1.-smoothstep(0.,.54,worldUV.y))*smoothstep(-.35,0.,worldUV.y))*smoothstep(.36,.68,canopy);
 col=mix(col,float3(.013,.078,.083),canopyMask*.38+layer(p+float2(32,18)+reflectionSlope*6.,1.).a*.18);
 float2 bp=ground+float2(7.*sin(t+worldUV.y*9.),t*22.);
 float2 bc=floor(bp/137.);
 float2 bd=mod(bp,137.)-30.-float2(hash(bc),hash(bc+4.))*77.;
 float br=2.+hash(bc+3.)*4.;
 float bubble=abs(length(bd)-br);
 col+=float3(.58,.87,.91)*(.29+.2*sin(t+bc.y))*exp(-bubble*1.7)*smoothstep(.55,.91,hash(bc+1.));
 col+=.57*oval(bd+br*.55,float2(1.25))*smoothstep(.55,.91,hash(bc+1.));
 col+=float3(.65,.83,.90)*rain.splash*.64;
 float4 leaf=layer(p,1.);
 float3 green=mix(leaf.rgb,leaf.rgb*float3(1.63,.74,.41),fall);
 green=mix(green,green*float3(.53,.87,1.04)+.23*smoothstep(.5,.81,moss),snow);
 col=mix(col,green*(.63+.52*canopy+.59*sun),leaf.a);
 col=pondLighting(col,day,gold,sky);
 col+=moonReflection(ground+4.*reflectionSlope,day)*(1.-leaf.a);
 col+=float3(.28,.53,.91)*(1.-day)*beam*(mirror+glitter)*(.58-.37*fish.a);
 col=mix(col,col*float3(.74,.88,1.)+.024,wet);
 col*=1.08-.77*dot(uv-.5,uv-.5);
 if(params.display.w>0.){
 for(int i=0;i<7;i++){
 float j=float(i);
 float2 d=p-garden.yz-float2(sin(j*2.4+t*.42),cos(j*2.4+t*.42))*(3.+j*2.6);
 col=mix(col,float3(1.,.69,.28),oval(d,float2(3.2)));
 }}
 // Pollen, drifting petals and nocturnal fireflies.
 float2 drift=world+float2(13.*sin(t*.4+worldUV.y*4.)-t*3.,-t*2.6);
 float2 cell=floor(drift/104.);
 float seed=hash(cell);
 float2 d=mod(drift,104.)-22.-float2(seed,hash(cell+1.))*60.;
 float blink=pow(.5+.5*sin(t*(1.+seed)+seed*49.),4.);
 col+=float3(1.,.96,.44)*blink*(.27+.95*(1.-day))*(oval(d,float2(2.2))+exp(-length(d)*.2));
 if(seed<.08+.24*spring+.12*fall){
 float a=seed*57.+.57*t;
 float2 petal=float2x2(cos(a),sin(a),-sin(a),cos(a))*d;
 col=mix(col,mix(float3(1.,.56,.63),float3(1.,.52,.12),fall),oval(petal,float2(6.,3.))*.85*(.4+.6*day));
 }
 if(wet>.01&&snow<.5){
 float tilt=clamp(params.controls.z*.24,-.65,.65);
 float2 streak=float2(world.x-world.y*tilt,world.y-t*565.);
 float2 id=floor(streak/float2(52.,109.));
 float chance=wet*(.32+.68*wet);
 if(hash(id+23.)<chance){
 float2 line=mod(streak,float2(52.,109.))-float2(4.,19.)-float2(hash(id),hash(id+3.))*float2(44.,71.);
 float length=mix(4.,15.,wet)*mix(.65,1.2,hash(id+11.));
 col+=float3(.58,.8,.9)*mix(.16,.29,wet)*oval(line,float2(mix(.65,1.05,wet),length));
 }
 }
 if(snow>.5){
 float2 flake=world+float2(12.*sin(t+worldUV.y*6.),-t*(31.+wet*43.));
 float2 grid=floor(flake/41.);
 col+=.76*oval(mod(flake,41.)-6.-float2(hash(grid),hash(grid+4.))*29.,float2(2.));
 }
 // Petals separate from the lotus and drift away.
 for(int i=0;i<3;i++){
 float age=mod(t+float(i)*6.,18.);
 float2 origin=i==0?float2(891,121):i==1?float2(87,501):float2(799,216);
 float2 v=world-origin-float2((i==1?1.:-1.)*age*10.+8.*sin(age),age*8.-24.*sin(min(1.,age)*3.14));
 col=mix(col,float3(1.,.51,.63),oval(v,float2(5.,3.))*day*(1.-smoothstep(14.,18.,age)));
 }
 float flight=mod(t+6.,32.);
 float2 bug=world-float2(1100.-flight*77.+40.*sin(t*2.),310.+85.*sin(t*.8)+21.*sin(t*2.1));
 bug=float2x2(.9,.43,-.43,.9)*bug;
 float wing=oval(float2(abs(bug.x+4.)-4.,abs(bug.y)-10.),float2(3.4,5.+5.*abs(sin(t*37.))));
 col=mix(col,float3(.75,1.,.95),wing*.62*day);
 col=mix(col,float3(.1,.76,.65),oval(bug,float2(14.,2.))*day);
 col=min(col,float3(.71))+.28*(1.-exp(-max(col-.71,float3(0.))*3.5));

 int theme=int(garden.w);
 if(theme==0)col+=float3(.055,.008,.03)*sky;
 if(theme==1)col*=float3(.79,1.11,.89);
 if(theme==2)col*=float3(.85,.93,1.19);
 if(theme==3)col*=float3(1.23,.97,.71);
 if(theme==4)col=mix(col,float3(.56,.71,.82),.16*sky+.05);
 if(theme==5)col=col.bgr*float3(1.24,.74,1.32)+float3(.12,0,.18)*mirror;
 if(theme==6)col=col*float3(.52,.82,1.12)+float3(.02,.91,1.)*(ring*.65+min(.32,abs(wave.x)*.18)+fish.a*.18);
 out.write(float4(max(float3(0.),col+(grain-.5)*.018),max(fish.a,leaf.a)),gid);
}
// Five by seven bitmap characters, low bit on the right.
constant int rows[63]={
0,0,0,0,0,4,0, 0,0,0,4,0,0,0, 0,4,0,0,4,0,0,
0,4,0,0,4,4,8, 0,4,4,31,4,4,0, 0,21,14,31,14,21,0,
14,17,17,17,17,17,14, 10,10,31,10,31,10,10, 14,17,23,21,23,16,14};
float3 sampleColor(texture2d<float> tex,float2 uv){return tex.sample(linearSampler,uv).rgb;}
float luma(float3 c){return dot(c,float3(.27,.64,.09));}
kernel void finish(texture2d<float> tex [[texture(0)]],texture2d<float,access::write> out [[texture(1)]],
 constant Params& params [[buffer(0)]],uint2 gid [[thread_position_in_grid]]){
 float2 res=float2(out.get_width(),out.get_height());
 float2 uv=(float2(gid)+.5)/res;
 float2 ratio=res/size;
 uv=(uv-.5)*ratio/(params.display.x>0.?max(ratio.x,ratio.y):min(ratio.x,ratio.y))+.5;
 if(any(uv<0.)||any(uv>1.)){out.write(float4(.016,.053,.067,1.),gid);return;}
 int style=int(params.controls.w);
 float2 px=1./size;
 float2 worldUV=uv+params.display.yz*px;
 float3 c=sampleColor(tex,uv);
 if(style==0){
 float3 halo=0.;
 for(int i=0;i<10;i++){
 float a=float(i)*2.4;
 halo+=max(float3(0.),sampleColor(tex,uv+float2(cos(a),sin(a))*(2.+float(i)*1.5)*px)-.51);
 }
 c=c*1.035+halo*.043;
 }else if(style==1){
 float2 grid=float2(208,113);
 float2 cell=worldUV*grid;
 float3 tile=sampleColor(tex,uv+(.5-fract(cell))/grid);
 int index=int(clamp(luma(tile)*11.,0.,8.));
 int2 bit=int2(fract(cell)*float2(6,8));
 float ink=bit.y<7?float((rows[index*7+bit.y]>>bit.x)&1):0.;
 c=tile*(.43+ink*1.17)+ink*float3(.072,.109,.094);
 }else if(style==2){
 float2 grid=float2(250,180);
 float2 cell=worldUV*grid;
 float3 tile=sampleColor(tex,uv+(.5-fract(cell))/grid);
 c=floor(tile*float3(12,16,13)+.45)/float3(12,16,13);
 c*=.89+.11*step(.12,fract(cell.y));
 }else{
 float3 a=sampleColor(tex,uv+px*float2(2,0)),b=sampleColor(tex,uv-px*float2(2,0));
 float3 d=sampleColor(tex,uv+px*float2(0,2)),e=sampleColor(tex,uv-px*float2(0,2));
 float edge=length(a-b)+length(d-e);
 float paper=hash(floor(worldUV*size*1.75))-.5;
 float3 wash=(a+b+d+e+c*3.)/7.;
 if(style==3){
 float density=clamp(luma(wash)*.98+edge*.37,0.,1.);
 c=mix(float3(.967,.931,.837),float3(.061,.088,.083),density)+paper*.063;
 c=mix(c,float3(.75,.185,.106),smoothstep(.13,.39,wash.r-wash.g));
 }else if(style==4){
 float3 pigment=sampleColor(tex,uv+px*3.*(valueNoise(worldUV*size*.16)-.5));
 c=mix(float3(1.,.91,.76),pow(max(float3(0.),mix(wash,pigment,.52)),float3(.72)),.76)-.095*edge+paper*.074;
 }else if(style==5){
 float3 neon=mix(float3(.04,.96,1.),float3(1.,.12,.65),smoothstep(-.1,.13,c.r-c.b));
 c=float3(.022,.013,.084)+neon*(edge*.79+luma(c)*.48)+c*.39;
 }else{
 float level=tex.sample(linearSampler,uv).a*(.68+.32*luma(wash))+.11*luma(wash);
 c=mix(float3(.77,.858,.798),float3(.10,.25,.217),level);
 c=mix(c,float3(.86,.274,.153),smoothstep(.08,.24,wash.r-wash.g));
 }
 }
 out.write(float4(c,1.),gid);
}
