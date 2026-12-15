#import <Cocoa/Cocoa.h>
#import "renderer.h"
static NSPanel *panel;
static BOOL pendingWall;
static NSWindow *pond;
static NSRect original;
static NSWindowStyleMask mask;
static NSWindowCollectionBehavior behavior;
static BOOL active;
static NSStatusItem *restore;
@interface PondMenu : NSObject
-(void)toggle:(id)sender;
@end
@implementation PondMenu
-(void)toggle:(id)sender {
    if (!active) {
        if(pond.styleMask & NSWindowStyleMaskFullScreen){
            pendingWall=YES;[pond toggleFullScreen:nil];
            return;
        }
        [panel orderOut:nil];
        restore=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
        restore.button.title=@"Koi ↗";
        restore.button.toolTip=@"Return to the pond window";
        restore.button.target=self;
        restore.button.action=@selector(toggle:);
        original=pond.frame;
        mask=pond.styleMask;
        behavior=pond.collectionBehavior;
        NSRect frame=pond.screen.frame;
        pond.styleMask=NSWindowStyleMaskBorderless;
        pond.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorStationary|NSWindowCollectionBehaviorIgnoresCycle;
        pond.level=CGWindowLevelForKey(kCGDesktopWindowLevelKey)+1;
        pond.ignoresMouseEvents=YES;
        [pond setFrame:frame display:YES];
        [pond orderFront:nil];
    } else {
        [NSStatusBar.systemStatusBar removeStatusItem:restore];
        restore=nil;
        [NSApp activateIgnoringOtherApps:YES];
        pond.ignoresMouseEvents=NO;
        pond.level=NSNormalWindowLevel;
        pond.collectionBehavior=behavior;
        pond.styleMask=mask;
        [pond setFrame:original display:YES];
        [pond makeKeyAndOrderFront:nil];
    }
    active=!active;
}
@end
static PondMenu *menu;
void setupDesktop(void){

    menu=[PondMenu new];
    NSMenuItem *item=[[NSMenuItem alloc] initWithTitle:@"Pond" action:nil keyEquivalent:@""];
    NSMenu *sub=[[NSMenu alloc] initWithTitle:@"Pond"];
    NSMenuItem *toggle=[sub addItemWithTitle:@"Wallpaper / Window" action:@selector(toggle:) keyEquivalent:@"d"];
    toggle.target=menu;
    item.submenu=sub;
    [NSApp.mainMenu addItem:item];
}
void toggleDesktop(void){[menu toggle:nil];}
bool desktopActive(void){return active;}
// Native UI state shared with the Rust simulation.
typedef struct {
 int theme,style,weather,count,water,light,wind,volume,clock,fps,season,night;
 int paused,desktop,press,quit;
 float x,y,hour,precip,windNow;
 float panX,panY,orbitX,tiltY;
 int dragging;
} Settings;
static Settings cfg={.count=5,.water=65,.light=70,.wind=50,.fps=1,.x=-1,.y=-1,.precip=-1};
static NSPoint dragStart,dragLast,clickPoint;
static BOOL tracking,dragged,cameraDrag;
static NSArray<NSArray*> *items;
static NSMutableArray<NSControl*> *controls;
static NSMutableArray<NSTextField*> *values;
static NSTextField *status;
static BOOL persist;
static NSUserDefaults *prefs;
static const int limits[]={6,6,3,30,100,100,100,100,1,2,3,1};
static void restoreSettings(NSData *saved){
    if(saved.length!=12*sizeof(int))return;
    int vals[12];
    [saved getBytes:vals length:sizeof(vals)];
    for(int i=0;i<12;i++)if(vals[i]>=(i==3)&&vals[i]<=limits[i])memcpy((char*)&cfg+i*sizeof(int),&vals[i],sizeof(int));
}


static void saveSettings(void){
    if(!persist)return;
    [prefs setObject:[NSData dataWithBytes:&cfg length:12*sizeof(int)] forKey:@"settings4"];
}
int readFish(double *v,int capacity){
    if(!persist)return 0;
    NSData *data=[prefs dataForKey:@"fish4"];
    if(data.length>capacity*sizeof(double))return 0;
    [data getBytes:v length:data.length];
    return (int)(data.length/sizeof(double));
}
void saveFish(const double *v,int n){
 @autoreleasepool {
    if(persist)[prefs setObject:[NSData dataWithBytes:v length:n*sizeof(double)] forKey:@"fish4"];
 }
}
static void refresh(void){
    for(int i=0;i<12;i++){
        int x;memcpy(&x,(char*)&cfg+i*sizeof(int),sizeof(int));
        NSControl *c=controls[i];
        if([c isKindOfClass:NSPopUpButton.class])[(NSPopUpButton*)c selectItemAtIndex:x];
        else if([c isKindOfClass:NSButton.class])[(NSButton*)c setState:x];
        else {
            c.intValue=x;
            values[i-3].stringValue=[NSString stringWithFormat:i==3?@"%d":@"%d%%",x];
        }
    }
    status.stringValue=cfg.weather==3?(cfg.precip<0?@"Baku · Offline cycle / Open-Meteo":@"Baku · Live / Open-Meteo"):@"Tab   Settings     ·     Space   Pause";
}
static void togglePanel(void){
    if(active)return;
    if(panel.visible){[panel orderOut:nil];[pond makeKeyWindow];return;}
    NSRect frame=pond.frame;
    NSRect screen=pond.screen.visibleFrame;
    NSPoint pt=NSMakePoint(MIN(NSMaxX(screen)-panel.frame.size.width,NSMaxX(frame)-panel.frame.size.width-18),MIN(NSMaxY(screen),MAX(NSMinY(screen)+panel.frame.size.height,NSMaxY(frame)-50)));
    [panel setFrameTopLeftPoint:pt];
    [panel orderFront:nil];
}
@interface GardenControls:NSObject<NSWindowDelegate,NSApplicationDelegate>
@end
@implementation GardenControls
-(void)windowDidExitFullScreen:(NSNotification*)note{if(pendingWall){pendingWall=NO;toggleDesktop();}}
-(BOOL)windowShouldClose:(NSWindow*)window{
    if(window==pond)cfg.quit=1;
    return YES;
}
-(NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication*)app{
    cfg.quit=1;return NSTerminateCancel;
}
-(void)change:(NSControl*)sender{
    NSInteger i=sender.tag;
    int v=[sender isKindOfClass:NSPopUpButton.class]?(int)[(NSPopUpButton*)sender indexOfSelectedItem]:sender.intValue;
    memcpy((char*)&cfg+i*sizeof(int),&v,sizeof(int));
    if(i==0){
        cfg.season=(int[]){0,1,1,2,3,1,1}[v];
        cfg.night=v==2||v==5||v==6;
        cfg.style=v==5?5:0;
    }
    [self update];
}
-(void)update{refresh();saveSettings();}
-(void)wall:(id)sender{toggleDesktop();}
-(void)settings:(id)sender{togglePanel();}
@end
static GardenControls *controller;
static NSTextField *label(NSView *view,NSString *name,int x,int y,int w,int size,BOOL bold){
    NSTextField *l=[NSTextField labelWithString:name];
    l.frame=NSMakeRect(x,y,w,size+7);
    l.font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];
    l.textColor=bold?[NSColor colorWithSRGBRed:.67 green:.94 blue:.81 alpha:1]:NSColor.whiteColor;
    [view addSubview:l];return l;
}
static void makePanel(void){
    panel=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,354,598) styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
    panel.releasedWhenClosed=NO;panel.floatingPanel=YES;panel.hidesOnDeactivate=YES;
    panel.movableByWindowBackground=YES;
    panel.opaque=NO;panel.backgroundColor=NSColor.clearColor;panel.hasShadow=YES;
    panel.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    panel.collectionBehavior=NSWindowCollectionBehaviorFullScreenAuxiliary;
    NSVisualEffectView *v=[[NSVisualEffectView alloc] initWithFrame:panel.contentView.bounds];
    v.material=NSVisualEffectMaterialHUDWindow;v.blendingMode=NSVisualEffectBlendingModeBehindWindow;
    v.state=NSVisualEffectStateActive;v.wantsLayer=YES;
    v.layer.cornerRadius=20;v.layer.masksToBounds=YES;
    v.layer.borderWidth=1;v.layer.borderColor=[NSColor colorWithWhite:1 alpha:.17].CGColor;
    panel.contentView=v;
    label(v,@"Stillwater Koi",22,548,240,23,YES);
    label(v,@"V4    /    METAL",24,525,230,10,YES);
    NSButton *close=[NSButton buttonWithTitle:@"✕" target:controller action:@selector(settings:)];
    close.frame=NSMakeRect(288,546,48,30);close.bordered=NO;[v addSubview:close];
    items=@[@[@"Sakura Garden",@"Emerald Forest",@"Moonlight",@"Autumn Kyoto",@"Winter Silence",@"Cyber Zen",@"Bioluminescence"],
    @[@"Cinematic",@"ASCII Pro",@"Pixel Art",@"Japanese Ink",@"Watercolor",@"Neon",@"Minimal Zen"],
    @[@"Dynamic",@"Clear",@"Precipitation",@"Bakü · Open-Meteo"]];
    NSArray *titles=@[@"Theme",@"Art style",@"Weather",@"Fish",@"Water",@"Sunlight",@"Wind",@"Audio",@"Local time",@"Frame rate",@"Season",@"Night"];
    controls=[NSMutableArray array];values=[NSMutableArray array];
    for(int i=0;i<12;i++){
        int y=490-i*36-(i>=3?9:0)-(i>=8?10:0);
        label(v,titles[i],24,y,100,13,NO);
        NSControl *c;
        if(i<3||i==9||i==10){
            NSPopUpButton *popup=[[NSPopUpButton alloc] initWithFrame:NSMakeRect(118,y-4,214,28) pullsDown:NO];
            [popup addItemsWithTitles:i<3?items[i]:i==9?@[@"30 FPS",@"60 FPS",@"120 FPS"]:@[@"Spring",@"Summer",@"Autumn",@"Winter"]];
            c=popup;
        }else if(i<8){
            NSSlider *s=[NSSlider sliderWithValue:0 minValue:i==3?1:0 maxValue:limits[i] target:controller action:@selector(change:)];
            s.continuous=YES;s.trackFillColor=[NSColor colorWithSRGBRed:.39 green:.84 blue:.73 alpha:1];
            s.frame=NSMakeRect(119,y,154,22);
            [values addObject:label(v,@"",283,y,55,12,YES)];
            c=s;
        }else{
            c=[NSButton checkboxWithTitle:i==8?@"Follow the system clock":@"Keep moonlight on" target:controller action:@selector(change:)];
            c.frame=NSMakeRect(120,y,211,23);
        }
        c.tag=i;c.target=controller;c.action=@selector(change:);[controls addObject:c];[v addSubview:c];
    }
    NSButton *wall=[NSButton buttonWithTitle:@"Show as wallpaper   ↗" target:controller action:@selector(wall:)];
    wall.frame=NSMakeRect(19,36,316,32);[v addSubview:wall];
    status=label(v,@"",25,12,308,11,YES);
    refresh();
}
static void weather(void){
    static NSTimeInterval next;
    double now=NSDate.timeIntervalSinceReferenceDate;
    if(!persist||cfg.weather!=3||now<next)return;
    next=now+900;
    NSURL *url=[NSURL URLWithString:@"https://api.open-meteo.com/v1/forecast?latitude=40.4093&longitude=49.8671&current=precipitation,wind_speed_10m"];
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
        NSDictionary *json=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
        if(![json isKindOfClass:NSDictionary.class])json=nil;
        NSDictionary *current=json[@"current"];
        if(![current isKindOfClass:NSDictionary.class])current=nil;
        NSNumber *mm=current[@"precipitation"],*wind=current[@"wind_speed_10m"];
        dispatch_async(dispatch_get_main_queue(),^{
            cfg.precip=[mm isKindOfClass:NSNumber.class]?MIN(1.,mm.floatValue*3.):-1.;
            cfg.windNow=[wind isKindOfClass:NSNumber.class]?MIN(1.,wind.floatValue/40.):0;
            refresh();
        });
    }] resume];
}
bool startGarden(const char *code,int mode){
 @autoreleasepool{
    if(mode==2)return startGPU(code,nil);
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
    controller=[GardenControls new];
    NSApp.delegate=controller;
    NSMenu *bar=[NSMenu new];NSApp.mainMenu=bar;
    NSMenuItem *app=[bar addItemWithTitle:@"Koi" action:nil keyEquivalent:@""];
    NSMenu *file=[NSMenu new];app.submenu=file;
    [file addItemWithTitle:@"Quit Stillwater Koi" action:@selector(terminate:) keyEquivalent:@"q"];
    [NSApp finishLaunching];
    pond=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,1100,792) styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable|NSWindowStyleMaskResizable backing:NSBackingStoreBuffered defer:NO];
    pond.releasedWhenClosed=NO;pond.delegate=controller;
    pond.title=@"Stillwater Koi    ·    Shift + Drag Camera    ·    Tab Settings";
    pond.minSize=NSMakeSize(500,380);
    pond.acceptsMouseMovedEvents=YES;[pond center];
    if(!startGPU(code,pond.contentView))return false;
    [pond makeKeyAndOrderFront:nil];[NSApp activateIgnoringOtherApps:YES];
    setupDesktop();
    persist=mode==0;
    prefs=NSUserDefaults.standardUserDefaults;
    if(persist)restoreSettings([prefs dataForKey:@"settings4"]);
    else {
        NSString *suite=[@"art.koigoleti.test." stringByAppendingString:NSUUID.UUID.UUIDString];
        prefs=[[NSUserDefaults alloc] initWithSuiteName:suite];
        persist=YES;
        saveSettings();
        double input[]={1.25,2.5},result[2]={0};
        saveFish(input,2);
        [prefs synchronize];
        prefs=[[NSUserDefaults alloc] initWithSuiteName:suite];
        NSData *saved=[prefs dataForKey:@"settings4"];
        NSCAssert(readFish(result,2)==2&&result[1]==2.5,@"Fish preferences failed");
        [prefs removePersistentDomainForName:suite];
        persist=NO;
        cfg.water=0;cfg.count=1;
        restoreSettings(saved);
        NSCAssert(cfg.water==65&&cfg.count==5,@"Settings restore failed");
    }
    makePanel();return true;
 }
}
static BOOL key(NSEvent *e){
    if(e.modifierFlags & NSEventModifierFlagCommand)return NO;
    if(e.isARepeat)return YES;
    NSString *k=e.charactersIgnoringModifiers.lowercaseString;
    if([k isEqual:@"\t"]||[k isEqual:@"h"])togglePanel();
    else if(e.keyCode==53){if(panel.visible)togglePanel();else cfg.quit=1;}
    else if([k isEqual:@" "])cfg.paused=!cfg.paused;
    else if([k isEqual:@"w"])toggleDesktop();
    else if([k isEqual:@"f"]&&!active)[pond toggleFullScreen:nil];
    else if([k isEqual:@"a"])cfg.style=(cfg.style+1)%7;
    else if([k isEqual:@"r"])cfg.weather=cfg.weather==2?1:2;
    else if([k isEqual:@"s"])cfg.season=(cfg.season+1)%4;
    else if([k isEqual:@"n"])cfg.night=!cfg.night;
    else if([k isEqual:@"m"])cfg.volume=cfg.volume?0:50;
    else return NO;
    refresh();saveSettings();return YES;
}
static void postPondMouse(NSEventType type,CGFloat x,CGFloat y,NSEventModifierFlags flags) {
    NSRect bounds=pond.contentView.bounds;
    NSPoint p=[pond.contentView convertPoint:NSMakePoint(bounds.size.width*x,bounds.size.height*y) toView:nil];
    [NSApp postEvent:[NSEvent mouseEventWithType:type location:p modifierFlags:flags
        timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:pond.windowNumber
        context:nil eventNumber:0 clickCount:1 pressure:1] atStart:NO];
}
void events(Settings *result,int test){
 @autoreleasepool{
    cfg.press=0;
    cfg.panX=cfg.panY=cfg.orbitX=cfg.tiltY=0;
    if(active||!pond.isKeyWindow)tracking=NO;
    if(test==121||test==124){
        BOOL reverse=test==124;
        postPondMouse(NSEventTypeLeftMouseDown,reverse?.15:.85,.5,0);
        postPondMouse(NSEventTypeLeftMouseDragged,reverse?.85:.15,.5,0);
        postPondMouse(NSEventTypeLeftMouseUp,reverse?.85:.15,.5,0);
    }
    if(test==127){
        postPondMouse(NSEventTypeLeftMouseDown,.5,.5,0);
        postPondMouse(NSEventTypeLeftMouseUp,.5,.5,0);
    }
    if(test==131||test==135){
        BOOL reverse=test==135;
        NSEventModifierFlags shift=NSEventModifierFlagShift;
        postPondMouse(NSEventTypeLeftMouseDown,.5,reverse?.75:.25,shift);
        postPondMouse(NSEventTypeLeftMouseDragged,.5,reverse?.25:.75,shift);
        postPondMouse(NSEventTypeLeftMouseUp,.5,reverse?.25:.75,shift);
    }
    NSRect bounds=pond.contentView.bounds;
    CGFloat inputScale=MAX(.001,MIN(bounds.size.width/1000.,bounds.size.height/720.));
    for(NSEvent *e;(e=[NSApp nextEventMatchingMask:NSEventMaskAny untilDate:NSDate.distantPast inMode:NSDefaultRunLoopMode dequeue:YES]);){
        if(e.type==NSEventTypeKeyDown&&key(e))continue;
        if(e.type==NSEventTypeLeftMouseDown){
            NSPoint pt=[pond.contentView convertPoint:e.locationInWindow fromView:nil];
            NSRect water=NSMakeRect(NSMidX(bounds)-500*inputScale,NSMidY(bounds)-360*inputScale,
                                    1000*inputScale,720*inputScale);
            tracking=e.window==pond&&!active&&NSPointInRect(pt,water);
            dragged=NO;
            cameraDrag=(e.modifierFlags & NSEventModifierFlagShift)!=0;
            dragStart=dragLast=pt;
        }else if(tracking&&e.window==pond&&!active&&
                 (e.type==NSEventTypeLeftMouseDragged||e.type==NSEventTypeLeftMouseUp)){
            NSPoint pt=[pond.contentView convertPoint:e.locationInWindow fromView:nil];
            if(hypot(pt.x-dragStart.x,pt.y-dragStart.y)>=4.)dragged=YES;
            BOOL shiftHeld=(e.modifierFlags & NSEventModifierFlagShift)!=0;
            cameraDrag|=shiftHeld;
            if(dragged){
                float dx=(dragLast.x-pt.x)/inputScale;
                float dy=(pt.y-dragLast.y)/inputScale;
                if(shiftHeld){
                    cfg.orbitX+=dx;
                    cfg.tiltY+=dy;
                }else{
                    cfg.panX+=dx;
                    cfg.panY+=dy;
                }
                dragLast=pt;
            }
            if(e.type==NSEventTypeLeftMouseUp){
                if(!dragged&&!cameraDrag){
                    cfg.press=1;cfg.paused=0;
                    clickPoint=dragStart;
                }
                tracking=NO;
            }
        }
        [NSApp sendEvent:e];
    }
    if(test>0){
        if(test==1||test==40)togglePanel();
        if(test==8){
            NSControl *slider=controls[3];
            slider.intValue=9;
            [controller change:slider];
            NSCAssert(cfg.count==9,@"Fish control");
            slider.intValue=5;[controller change:slider];
            if(getenv("KOI_PANEL_CAPTURE")){
                NSView *v=panel.contentView;
                NSBitmapImageRep *rep=[v bitmapImageRepForCachingDisplayInRect:v.bounds];
                [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
                [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@"target/panel.png" atomically:YES];
            }
        }
        if(test==50||test==66)toggleDesktop();
        cfg.style=(test/15)%7;
        if(test==80)cfg.count=30;
        if(test==110)cfg.count=5;
    }
    [NSApp updateWindows];
    NSSize s=pond.contentView.bounds.size;
    CGFloat scale=MAX(.001,MIN(s.width/1000.,s.height/720.));
    NSPoint m=cfg.press?clickPoint:[pond.contentView convertPoint:pond.mouseLocationOutsideOfEventStream fromView:nil];
    cfg.dragging=tracking;
    cfg.x=(m.x-s.width*.5)/scale+500;cfg.y=(s.height*.5-m.y)/scale+360;
    cfg.desktop=active;
    CGFloat dpi=pond.backingScaleFactor;
    CGSize dimensions=CGSizeMake(MAX(1,round(s.width*dpi)),MAX(1,round(s.height*dpi)));
    if(!CGSizeEqualToSize(surface.drawableSize,dimensions))surface.drawableSize=dimensions;
    if(cfg.clock){
        NSDateComponents *time=[NSCalendar.currentCalendar components:NSCalendarUnitHour|NSCalendarUnitMinute fromDate:NSDate.date];
        cfg.hour=time.hour+time.minute/60.f;
    }
    weather();
    *result=cfg;
 }
}
