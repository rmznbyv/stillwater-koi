// Perspective rays share the same world-space water plane from either side.
struct PrototypeHit {
 float depth;
 float3 normal;
 float3 color;
};

void prototypeEllipsoid(thread PrototypeHit& hit,float3 origin,float3 ray,
                        float3 center,float3 radii,float3 color){
 float3 p=(origin-center)/radii;
 float3 d=ray/radii;
 float a=dot(d,d),b=dot(p,d),c=dot(p,p)-1.;
 float discriminant=b*b-a*c;
 if(discriminant<0.)return;
 float depth=(-b-sqrt(discriminant))/a;
 if(depth<=.001||depth>=hit.depth)return;
 hit={depth,normalize((p+d*depth)/radii),color};
}

float3 prototypeSky(float3 ray){
 float sun=max(0.,dot(ray,normalize(float3(-.55,.8,-.3))));
 return mix(float3(.28,.49,.52),float3(.62,.77,.77),smoothstep(0.,.7,ray.y))
        +float3(.45,.36,.22)*pow(sun,24.);
}

struct PondFish {
 float4 motion;
 float4 spine[16];
};

constant float2 koiRing[8]={
 {1.,0.},{.707107,.707107},{0.,1.},{-.707107,.707107},
 {-1.,0.},{-.707107,-.707107},{0.,-1.},{.707107,-.707107}
};

float3x3 koiFrame(constant PondFish& koi,int index){
 float3 direction=koi.spine[max(index-1,0)].xyz-koi.spine[min(index+1,15)].xyz;
 float3 forward=dot(direction,direction)>1e-8?normalize(direction):float3(1,0,0);
 float3 side=normalize(cross(forward,float3(0,1,0)));
 float3 up=cross(side,forward);
 float bank=koi.motion.w*(1.-.68*float(index)/15.);
 return float3x3(forward,up*cos(bank)+side*sin(bank),side*cos(bank)-up*sin(bank));
}

float2 koiRadius(int index){
 float u=float(index)/15.;
 float width=u<.25?.032+.09*sqrt(u/.25):.021+.101*pow(clamp((.82-u)/.57,0.,1.),1.15);
 float height=width*mix(.83,.66,u);
 if(index==0)return float2(0.);
 return float2(height,width);
}

bool koiTriangle(float3 origin,float3 ray,float3 a,float3 b,float3 c,
                 thread float& distance,thread float2& uv){
 float3 ab=b-a,ac=c-a;
 float3 crossRay=cross(ray,ac);
 float determinant=dot(ab,crossRay);
 if(abs(determinant)<1e-8)return false;
 float3 fromA=origin-a;
 float3 crossEdge=cross(fromA,ab);
 uv=float2(dot(fromA,crossRay),dot(ray,crossEdge))/determinant;
 if(any(uv<0.)||uv.x+uv.y>1.)return false;
 float t=dot(ac,crossEdge)/determinant;
 if(t<=.001||t>=distance)return false;
 distance=t;
 return true;
}

float3 koiPigment(float u,float v,int kind){
 const float3 pearl=float3(239,231,202)/255.;
 float spot=sin(u*24.+v*13.)+.64*cos(u*42.-v*35.)+.5*cos(u*13.+v*40.);
 float scales=max(0.,cos(u*200.+cos(v*123.))*cos(v*126.));
 float3 color=kind==0?mix(pearl,float3(249,91,47)/255.,clamp((spot-.12)*6.,0.,1.)):
              kind==1?mix(pearl,float3(49,70,83)/255.,clamp((-spot-.15)*5.,0.,1.)):
                      mix(float3(230,188,108),float3(246,140,46),clamp(spot*4.,0.,1.))/255.;
 return mix(color,float3(1.,.96,.85),scales*.11);
}

void koiBody(thread PrototypeHit& hit,float3 origin,float3 ray,constant PondFish& koi,int kind){
 float length=koi.motion.x;
 for(int i=0;i<15;i++){
  float3 a=koi.spine[i].xyz,b=koi.spine[i+1].xyz;
  float2 ra=koiRadius(i)*length,rb=koiRadius(i+1)*length;
  float3 relative=(a+b)*.5-origin;
  float closest=clamp(dot(relative,ray),0.,hit.depth);
  float bound=distance(a,b)*.5+max(ra.y,rb.y);
  if(distance(relative,ray*closest)>bound)continue;
  float3x3 fa=koiFrame(koi,i),fb=koiFrame(koi,i+1);
  for(int j=0;j<8;j++){
   float2 r=koiRing[j],s=koiRing[(j+1)%8];
   float3 ar=a+fa*float3(0.,r*ra),av=a+fa*float3(0.,s*ra);
   float3 br=b+fb*float3(0.,r*rb),bs=b+fb*float3(0.,s*rb);
   float2 uv;
   float along,around;
   if(koiTriangle(origin,ray,ar,av,br,hit.depth,uv)){
    along=uv.y;
    around=uv.x;
   }else if(koiTriangle(origin,ray,bs,br,av,hit.depth,uv)){
    along=1.-uv.y;
    around=1.-uv.x;
   }else continue;
   float2 ring=mix(r,s,around);
   // Use the smooth radial frame for lighting across the facets.
   float3 radial=float3(0.,ring.x/.78,ring.y);
   hit.normal=normalize(mix(fa*radial,fb*radial,along));
   hit.color=koiPigment((float(i)+along)/15.,-ring.y*mix(ra.y,rb.y,along)/length,kind);
  }
 }
}

constant float2 koiTailOutline[8]={
 {.098,0.},{.059,.049},{-.023,.096},{-.035,.061},
 {.006,0.},{-.035,-.056},{-.016,-.085},{.060,-.044}
};

void koiTail(thread PrototypeHit& hit,float3 origin,float3 ray,float beat){
 const float3 center=float3(.047,0.,0.);
 for(int j=0;j<8;j++){
  float2 a=koiTailOutline[j],b=koiTailOutline[(j+1)%8];
  float bend=.38*sin(beat-6.3);
  float3 edgeA=float3(a,(center.x-a.x)*bend+a.y*.13);
  float3 edgeB=float3(b,(center.x-b.x)*bend+b.y*.13);
  float2 uv;
  if(koiTriangle(origin,ray,center,edgeA,edgeB,hit.depth,uv)){
   float3 normal=normalize(float3(bend,-.13,1.));
   hit.normal=dot(normal,ray)<0.?normal:-normal;
   float2 p=center.xy+uv.x*(a-center.xy)+uv.y*(b-center.xy);
   float ribs=pow(max(0.,cos(29.*atan2(p.y,.105-p.x))),3.);
   hit.color=mix(float3(.38,.48,.37),float3(.79,.79,.61),.32+ribs*.21);
  }
 }
}

void koiDetail(thread PrototypeHit& hit,float3 origin,float3 ray,constant PondFish& koi,int index){
 const float3 fin=float3(.67,.72,.60);
 float3x3 frame=koiFrame(koi,index),local=transpose(frame);
 float3 from=local*(origin-koi.spine[index].xyz)/koi.motion.x;
 float3 direction=local*ray/koi.motion.x;
 PrototypeHit detail={hit.depth,float3(0.),float3(0.)};
 if(index==15){
  prototypeEllipsoid(detail,from,direction,float3(.028,0,0),float3(.057,.025,.018),fin);
  koiTail(detail,from,direction,koi.motion.y);
 }else if(index==5){
  float beat=koi.motion.y*1.56;
  float sweep=mix(.027,.012,clamp(koi.motion.z/150.,0.,1.));
  float3 color=mix(fin,float3(.82,.76,.53),.35);
  prototypeEllipsoid(detail,from,direction,float3(-.038,-.034+sweep*sin(beat),.102),
                     float3(.099,.014,.067),color);
  prototypeEllipsoid(detail,from,direction,float3(-.038,-.034+sweep*sin(beat+1.1),-.102),
                     float3(.099,.014,.067),color);
  prototypeEllipsoid(detail,from,direction,float3(-.061,.083,0),float3(.139,.037,.015),color);
 }else{
  const float3 eye=float3(.022,.025,.019);
  prototypeEllipsoid(detail,from,direction,float3(0,.025,.064),float3(.016,.018,.016),eye);
  prototypeEllipsoid(detail,from,direction,float3(0,.025,-.064),float3(.016,.018,.016),eye);
 }
 if(detail.depth<hit.depth){
  detail.normal=frame*detail.normal;
  hit=detail;
 }
}

float3 prototypeWater(float3 origin,float3 ray,float limit,float time,
                      float2 view,constant Params& params,constant PondFish* school,int count,thread bool& koi){
 PrototypeHit hit={limit,float3(0,1,0),float3(0)};
 float3 floorColor=float3(.34,.29,.20);
 if(ray.y<-.001){
  float depth=(-2.65-origin.y)/ray.y;
  if(depth>.001&&depth<limit)hit={depth,float3(0,1,0),floorColor};
 }
 float2 home=floor((view+size*.5)/200.);
 for(int z=-3;z<=3;z++){
 for(int x=-3;x<=3;x++){
  PondStone rock=pondStone(home+float2(x,z));
  float2 position=(rock.center-view-size*.5)*.01;
  float width=rock.width*.01,height=rock.height*.01;
  prototypeEllipsoid(hit,origin,ray,float3(position.x,-2.65+height*.22,position.y),
                     float3(width,height,width*.77),rock.color);
 }}
 koi=false;
 for(int i=0;i<count;i++){
  constant PondFish& fish=school[i];
  float3 relative=fish.spine[7].xyz-origin;
  float closest=clamp(dot(relative,ray),0.,hit.depth);
  if(distance(relative,ray*closest)>fish.motion.x*.79)continue;
  float previous=hit.depth;
  koiBody(hit,origin,ray,fish,i%3);
  koiDetail(hit,origin,ray,fish,1);
  koiDetail(hit,origin,ray,fish,5);
  koiDetail(hit,origin,ray,fish,15);
  koi=koi||hit.depth<previous;
 }

 float3 haze=float3(.047,.24,.245);
 if(hit.depth>=limit)return haze;
 float3 p=origin+ray*hit.depth;
 float light=max(0.,dot(hit.normal,normalize(float3(-.55,.8,-.3))));
 float ripple=sin(p.x*9.+p.z*3.+time+sin(p.z*7.))*sin(p.z*8.-p.x*2.-time*.8);
 float caustic=pow(max(0.,ripple),5.);
 float grain=koi?1.:.76+.31*clouds(p.xz*7.+p.y*3.);
 float2 world=p.xz*100.+size*.5+view;
 float canopy=clouds(world*.012+float2(time*.035,time*-.018));
 float sun=params.controls.y*daylightBeam(world,time)*smoothstep(.26,.75,canopy)*1.65;
 float day=params.clockData.y;
 float3 lit=hit.color*(.41+(.19+.49*day)*light+caustic*(.04+.17*sun))*grain;
 float specular=pow(max(0.,dot(reflect(ray,hit.normal),normalize(float3(-.55,.8,-.3)))),28.);
 lit+=float3(.82,.91,.8)*specular*(koi?.19:.08)*sun;
 float3 transmission=exp(-min(hit.depth,24.)*float3(.15,.071,.063));
 return lit*transmission+haze*(1.-transmission);
}

kernel void prototypeScene(texture2d<float,access::write> out [[texture(0)]],
 texture2d<float> atlas [[texture(1)]],texture2d<float> classic [[texture(2)]],
 constant Params& params [[buffer(0)]],constant float4& camera [[buffer(1)]],
 constant PondFish* school [[buffer(2)]],uint2 gid [[thread_position_in_grid]]){
 float time=params.clockData.x;
 float dive=camera.x;
 float wet=params.garden.x<2.5?params.clockData.w:0.;
 float2 view=params.display.yz;
 int count=int(camera.z);
 float azimuth=camera.y*smoothstep(0.,.35,dive);
 float height=mix(5.8,-1.38,dive);
 float distance=mix(.01,4.45,smoothstep(0.,.85,dive));
 float3 eye=float3(distance*sin(azimuth),height,distance*cos(azimuth));
 // Keep the center of the current pond view under the camera as it tilts.
 float3 target=float3(0,-.65*smoothstep(.38,.72,dive),0);
 float3 forward=normalize(target-eye);
 float3 right=normalize(cross(forward,float3(0,1,0)));
 float3 up=cross(right,forward);
 float2 dimensions=float2(out.get_width(),out.get_height());
 float2 pixelUV=(float2(gid)+.5)/dimensions;
 float2 uv=(2.*(float2(gid)+.5)-dimensions)/dimensions.y;
 float perspective=smoothstep(.08,.52,dive);
 float3 screen=uv.x*right-uv.y*up;
 eye+=screen*(3.6*(1.-perspective));
 float3 ray=normalize(forward+.51*perspective*screen);
 bool underwater=eye.y<0.;
 float surfaceDepth=abs(ray.y)>.0001?-eye.y/ray.y:-1.;
 bool crosses=surfaceDepth>0.&&surfaceDepth<80.;
 bool koi=false;
 float day=params.clockData.y,gold=params.clockData.z;
 float sky=.5;
 float3 moonlight=float3(0.);
 float3 color=underwater?prototypeWater(eye,ray,crosses?surfaceDepth:80.,time,view,params,school,count,koi):prototypeSky(ray);
 if(crosses&&(!underwater||all(color==float3(.047,.24,.245)))){
  float3 surfacePoint=eye+ray*surfaceDepth;
  float2 pondPoint=surfacePoint.xz*100.+size*.5;
  float2 world=pondPoint+view;
  RainSurface rain={float2(0),0.,0.};
  if(wet>.01)rain=rainSurface(world,time,wet);
  float2 waves=.025*float2(sin(world.x*.03+world.y*.02+time),cos(world.y*.04-time*1.4));
  float3 normal=normalize(float3(waves.x+rain.slope.x*.32,1.,waves.y+rain.slope.y*.32));
  if(underwater)normal=-normal;
  float fresnel=.02+.98*pow(1.-clamp(dot(-ray,normal),0.,1.),5.);
  float3 bent=refract(ray,normal,underwater?1.333:.75);
  bool transmitted=dot(bent,bent)>.01&&(underwater?bent.y>0.:bent.y<0.);
  if(underwater){
   float3 reflection=reflect(ray,normal);
   bool reflectedKoi=false;
   float3 reflected=prototypeWater(surfacePoint+float3(0,-.002,0),reflection,80.,time,view,params,school,count,reflectedKoi);
   color=transmitted?mix(prototypeSky(bent),reflected,fresnel):reflected;
   color=mix(color,float3(.047,.24,.245),1.-exp(-surfaceDepth*.073));
  }else{
   float3 reflected=prototypeSky(reflect(ray,normal));
   float3 below=transmitted?prototypeWater(surfacePoint+float3(0,-.002,0),bent,80.,time,view,params,school,count,koi):float3(.047,.24,.245);
   color=mix(below,reflected,fresnel);
  }
  color+=float3(.37,.68,.73)*rain.ring*.48*exp(-surfaceDepth*.054);
  if(!underwater)color+=float3(.62,.83,.88)*rain.splash*.36;
  float2 reflectionSlope=waves*100.+rain.slope*params.controls.x;
  sky=clouds((world+reflectionSlope*4.)*.018+float2(.04*time,.02*time));
  float canopy=clouds(world*.012+float2(time*.035,time*-.018));
  float beam=daylightBeam(world,time);
  float sun=params.controls.y*beam*smoothstep(.26,.75,canopy)*1.65;
  float mirror=smoothstep(.42,.85,sky)*(.12+.81*sun);
  float glitter=smoothstep(1.21,1.91,dot(reflectionSlope,float2(.62,.53)))*(.14+sun);
  float visibility=underwater?(transmitted?exp(-surfaceDepth*.22)*.65:0.):1.;
  float3 shine=mix(float3(.48,1.,.95),float3(1.,.79,.34),gold);
  color+=shine*(mirror*.49+glitter*.64)*visibility*(koi?.28:1.);
  moonlight=visibility*(moonReflection(world+4.*reflectionSlope,day)
     +float3(.28,.53,.91)*(1.-day)*beam*(mirror+glitter)*(koi?.21:.58));
  if(all(pondPoint>=0.)&&all(pondPoint<size)){
   float4 leaves=layer(pondPoint,1.);
   color=mix(color,leaves.rgb*(underwater?.62:1.),leaves.a);
   moonlight*=1.-leaves.a;
   koi=koi&&leaves.a<.5;
  }
 }
 color=pondLighting(color,day,gold,sky)+moonlight;
 color*=1.-.10*dot(uv,uv);
 float4 result=float4(clamp(color,0.,1.),koi?1.:0.);
 if(camera.w<1.)result=mix(classic.sample(linearSampler,pixelUV),result,camera.w);
 out.write(result,gid);
}
