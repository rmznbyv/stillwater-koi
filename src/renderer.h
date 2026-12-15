#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
static id<MTLDevice> gpu;
static id<MTLCommandQueue> queue;
static id<MTLBuffer> fishBuffer;
static const NSUInteger fishStride=17*4*sizeof(float);
static id<MTLTexture> atlas,scene,diveScene,field,other,forceMap,output;
static id<MTLComputePipelineState> propagate,shiftWaves,shade,finish,prototypeScene;
static CAMetalLayer *surface;
static id<MTLTexture> texture(int w,int h,MTLPixelFormat format){
    MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO];
    desc.storageMode=MTLStorageModeShared;
    desc.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
    return [gpu newTextureWithDescriptor:desc];
}
static id<MTLComputePipelineState> pipeline(id<MTLLibrary> lib,NSString *name){
    NSError *error=nil;
    id<MTLFunction> f=[lib newFunctionWithName:name];
    if(!f)return nil;
    id state=[gpu newComputePipelineStateWithFunction:f error:&error];
    if(!state)NSLog(@"%@",error);
    return state;
}
static bool startGPU(const char *code,NSView *view){
    gpu=MTLCreateSystemDefaultDevice();
    if(!gpu)return false;
    NSError *error=nil;
    id<MTLLibrary> lib=[gpu newLibraryWithSource:[NSString stringWithUTF8String:code] options:nil error:&error];
    if(!lib){NSLog(@"%@",error);return false;}
    propagate=pipeline(lib,@"propagate");
    shiftWaves=pipeline(lib,@"shiftWaves");
    shade=pipeline(lib,@"pondScene");
    finish=pipeline(lib,@"finish");
    prototypeScene=pipeline(lib,@"prototypeScene");
    if(!propagate||!shiftWaves||!shade||!finish||!prototypeScene)return false;
    queue=[gpu newCommandQueue];
    fishBuffer=[gpu newBufferWithLength:30*fishStride options:MTLResourceStorageModeShared];
    if(!fishBuffer)return false;
    atlas=texture(500,720,MTLPixelFormatRGBA8Unorm);
    scene=texture(1250,900,MTLPixelFormatRGBA8Unorm);
    diveScene=texture(1250,900,MTLPixelFormatRGBA8Unorm);
    field=texture(500,360,MTLPixelFormatRG32Float);
    other=texture(500,360,MTLPixelFormatRG32Float);
    forceMap=texture(500,360,MTLPixelFormatR32Float);
    void *blank=calloc(500*360,8);
    [field replaceRegion:MTLRegionMake2D(0,0,500,360) mipmapLevel:0 withBytes:blank bytesPerRow:4000];
    free(blank);
    if(view){
        surface=[CAMetalLayer layer];
        surface.device=gpu;
        surface.framebufferOnly=NO;
        surface.pixelFormat=MTLPixelFormatBGRA8Unorm;
        view.wantsLayer=YES;
        view.layer=surface;
    }else output=texture(1250,900,MTLPixelFormatRGBA8Unorm);
    return true;
}
static void runPass(id<MTLCommandBuffer> cmd,id<MTLComputePipelineState> pipeline,NSArray<id<MTLTexture>> *textures,const float *values,int count,int width,int height){
    id<MTLComputeCommandEncoder> enc=[cmd computeCommandEncoder];
    [enc setComputePipelineState:pipeline];
    for(NSUInteger i=0;i<textures.count;i++) [enc setTexture:textures[i] atIndex:i];
    [enc setBytes:values length:count*sizeof(float) atIndex:0];
    [enc dispatchThreads:MTLSizeMake(width,height,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
    [enc endEncoding];
}
// Shared input textures are reused only after the previous command buffer completes.
bool renderFrame(const void *pixels,const float *forces,const float *params,int steps,const float *shift,const float *camera,const float *fish,void *raw){
 @autoreleasepool {
    id<CAMetalDrawable> drawable=[surface nextDrawable];
    id<MTLTexture> dest=raw?output:drawable.texture;
    if(!dest)return true;
    [atlas replaceRegion:MTLRegionMake2D(0,0,500,720) mipmapLevel:0 withBytes:pixels bytesPerRow:2000];
    if(steps)[forceMap replaceRegion:MTLRegionMake2D(0,0,500,360) mipmapLevel:0 withBytes:forces bytesPerRow:2000];
    id<MTLCommandBuffer> cmd=[queue commandBuffer];
    if(shift[0]!=0||shift[1]!=0){
        runPass(cmd,shiftWaves,@[field,other],shift,2,500,360);
        id<MTLTexture> tmp=field;field=other;other=tmp;
    }
    for(int i=0;i<steps;i++){
        float forceScale=i==0?1:0;
        runPass(cmd,propagate,@[field,other,forceMap],&forceScale,1,500,360);
        id<MTLTexture> tmp=field;field=other;other=tmp;
    }
    if(camera[3]<1.f)runPass(cmd,shade,@[atlas,field,scene],params,16,1250,900);
    id<MTLTexture> image=scene;
    if(camera[0]>0){
        id<MTLComputeCommandEncoder> enc=[cmd computeCommandEncoder];
        [enc setComputePipelineState:prototypeScene];
        [enc setTexture:diveScene atIndex:0];
        [enc setTexture:atlas atIndex:1];
        [enc setTexture:scene atIndex:2];
        [enc setBytes:params length:16*sizeof(float) atIndex:0];
        [enc setBytes:camera length:4*sizeof(float) atIndex:1];
        memcpy(fishBuffer.contents,fish,(NSUInteger)camera[2]*fishStride);
        [enc setBuffer:fishBuffer offset:0 atIndex:2];
        [enc dispatchThreads:MTLSizeMake(1250,900,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
        [enc endEncoding];
        image=diveScene;
    }
    runPass(cmd,finish,@[image,dest],params,16,(int)dest.width,(int)dest.height);
    if(drawable)[cmd presentDrawable:drawable];
    [cmd commit];[cmd waitUntilCompleted];
    if(cmd.error){NSLog(@"%@",cmd.error);return false;}
    if(raw)[dest getBytes:raw bytesPerRow:5000 fromRegion:MTLRegionMake2D(0,0,1250,900) mipmapLevel:0];
    return true;
 }
}
