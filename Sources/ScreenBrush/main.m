#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>

static const NSInteger ScreenTargetAuto = 0;
static const NSInteger ScreenTargetAll = -1;
static const OSType ScreenBrushHotKeySignature = 'SBhk';
static const UInt32 ScreenBrushHotKeyToggleDrawing = 1;
static const UInt32 ScreenBrushHotKeyClear = 2;
static const UInt32 ScreenBrushHotKeyShowPanel = 3;

@class DrawingCanvasView;

@interface BrushStroke : NSObject
@property (nonatomic, copy) NSString *strokeID;
@property (nonatomic, strong) NSColor *color;
@property (nonatomic) CGFloat width;
@property (nonatomic, strong) NSMutableArray<NSValue *> *points;
@end

@implementation BrushStroke
@end

@interface DrawingCanvasView : NSView
@property (nonatomic, strong) NSColor *currentColor;
@property (nonatomic) CGFloat strokeWidth;
@property (nonatomic) BOOL drawingEnabled;
@property (nonatomic, copy) NSString *screenBadgeText;
@property (nonatomic) BOOL screenBadgeVisible;
@property (nonatomic, copy) void (^onStrokeCommitted)(DrawingCanvasView *canvas, NSString *strokeID);
- (BOOL)removeStrokeWithID:(NSString *)strokeID;
- (void)clearStrokes;
@end

@implementation DrawingCanvasView {
    NSMutableArray<BrushStroke *> *_strokes;
    BrushStroke *_activeStroke;
}

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        _strokes = [NSMutableArray array];
        _currentColor = NSColor.systemRedColor;
        _strokeWidth = 6.0;
        _drawingEnabled = NO;
        _screenBadgeText = @"";
        _screenBadgeVisible = NO;
        self.wantsLayer = YES;
        self.layer.backgroundColor = NSColor.clearColor.CGColor;
        self.layer.opaque = NO;
    }
    return self;
}

- (BOOL)isOpaque {
    return NO;
}

- (BOOL)acceptsFirstResponder {
    return YES;
}

- (void)setDrawingEnabled:(BOOL)drawingEnabled {
    _drawingEnabled = drawingEnabled;
    [self discardCursorRects];
    [self.window invalidateCursorRectsForView:self];
}

- (void)resetCursorRects {
    if (self.drawingEnabled) {
        [self addCursorRect:self.bounds cursor:NSCursor.crosshairCursor];
    }
}

- (void)drawRect:(NSRect)dirtyRect {
    [super drawRect:dirtyRect];

    CGContextRef context = NSGraphicsContext.currentContext.CGContext;
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);

    for (BrushStroke *stroke in _strokes) {
        [self drawStroke:stroke inContext:context];
    }

    if (_activeStroke) {
        [self drawStroke:_activeStroke inContext:context];
    }

    if (self.screenBadgeVisible && self.screenBadgeText.length > 0) {
        [self drawScreenBadge];
    }
}

- (void)setScreenBadgeText:(NSString *)screenBadgeText {
    _screenBadgeText = [screenBadgeText copy];
    self.needsDisplay = YES;
}

- (void)setScreenBadgeVisible:(BOOL)screenBadgeVisible {
    _screenBadgeVisible = screenBadgeVisible;
    self.needsDisplay = YES;
}

- (void)mouseDown:(NSEvent *)event {
    if (!self.drawingEnabled) {
        return;
    }

    [self.window makeKeyWindow];

    BrushStroke *stroke = [BrushStroke new];
    stroke.strokeID = NSUUID.UUID.UUIDString;
    stroke.color = self.currentColor;
    stroke.width = self.strokeWidth;
    stroke.points = [NSMutableArray array];
    [stroke.points addObject:[NSValue valueWithPoint:[self convertPoint:event.locationInWindow fromView:nil]]];
    _activeStroke = stroke;
    self.needsDisplay = YES;
}

- (void)mouseDragged:(NSEvent *)event {
    if (!self.drawingEnabled || !_activeStroke) {
        return;
    }

    [_activeStroke.points addObject:[NSValue valueWithPoint:[self convertPoint:event.locationInWindow fromView:nil]]];
    self.needsDisplay = YES;
}

- (void)mouseUp:(NSEvent *)event {
    if (!self.drawingEnabled || !_activeStroke) {
        return;
    }

    [_activeStroke.points addObject:[NSValue valueWithPoint:[self convertPoint:event.locationInWindow fromView:nil]]];
    BrushStroke *finishedStroke = _activeStroke;
    _activeStroke = nil;

    if (finishedStroke.points.count > 1) {
        [_strokes addObject:finishedStroke];
        if (self.onStrokeCommitted) {
            self.onStrokeCommitted(self, finishedStroke.strokeID);
        }
    }

    self.needsDisplay = YES;
}

- (BOOL)removeStrokeWithID:(NSString *)strokeID {
    NSUInteger index = [_strokes indexOfObjectPassingTest:^BOOL(BrushStroke *stroke, NSUInteger idx, BOOL *stop) {
        return [stroke.strokeID isEqualToString:strokeID];
    }];

    if (index == NSNotFound) {
        return NO;
    }

    [_strokes removeObjectAtIndex:index];
    self.needsDisplay = YES;
    return YES;
}

- (void)clearStrokes {
    _activeStroke = nil;
    [_strokes removeAllObjects];
    self.needsDisplay = YES;
}

- (void)drawStroke:(BrushStroke *)stroke inContext:(CGContextRef)context {
    if (stroke.points.count == 0) {
        return;
    }

    CGContextSaveGState(context);
    CGContextSetStrokeColorWithColor(context, stroke.color.CGColor);
    CGContextSetLineWidth(context, stroke.width);
    CGContextBeginPath(context);

    CGPoint firstPoint = stroke.points.firstObject.pointValue;
    CGContextMoveToPoint(context, firstPoint.x, firstPoint.y);

    for (NSUInteger index = 1; index < stroke.points.count; index++) {
        CGPoint point = stroke.points[index].pointValue;
        CGContextAddLineToPoint(context, point.x, point.y);
    }

    if (stroke.points.count == 1) {
        CGContextAddLineToPoint(context, firstPoint.x + 0.01, firstPoint.y + 0.01);
    }

    CGContextStrokePath(context);
    CGContextRestoreGState(context);
}

- (void)drawScreenBadge {
    NSDictionary<NSAttributedStringKey, id> *attributes = @{
        NSFontAttributeName: [NSFont systemFontOfSize:22 weight:NSFontWeightSemibold],
        NSForegroundColorAttributeName: NSColor.whiteColor
    };
    NSSize textSize = [self.screenBadgeText sizeWithAttributes:attributes];
    CGFloat width = textSize.width + 32.0;
    CGFloat height = 44.0;
    NSRect badgeRect = NSMakeRect(20.0, self.bounds.size.height - height - 24.0, width, height);

    [[NSColor.blackColor colorWithAlphaComponent:0.68] setFill];
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:badgeRect xRadius:10.0 yRadius:10.0];
    [path fill];

    NSRect textRect = NSMakeRect(NSMinX(badgeRect) + 16.0, NSMidY(badgeRect) - textSize.height / 2.0, textSize.width, textSize.height);
    [self.screenBadgeText drawInRect:textRect withAttributes:attributes];
}

@end

@interface OverlayWindow : NSWindow
@property (nonatomic) CGDirectDisplayID displayID;
- (instancetype)initWithScreen:(NSScreen *)screen canvas:(DrawingCanvasView *)canvas;
@end

@implementation OverlayWindow

- (instancetype)initWithScreen:(NSScreen *)screen canvas:(DrawingCanvasView *)canvas {
    NSRect contentRect = NSMakeRect(0, 0, screen.frame.size.width, screen.frame.size.height);
    self = [super initWithContentRect:contentRect
                            styleMask:NSWindowStyleMaskBorderless
                              backing:NSBackingStoreBuffered
                                defer:NO
                               screen:screen];
    if (self) {
        self.displayID = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        self.contentView = canvas;
        [self setFrame:screen.frame display:YES];
        self.opaque = NO;
        self.backgroundColor = NSColor.clearColor;
        self.hasShadow = NO;
        self.level = NSScreenSaverWindowLevel;
        self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
            NSWindowCollectionBehaviorFullScreenAuxiliary |
            NSWindowCollectionBehaviorIgnoresCycle |
            NSWindowCollectionBehaviorStationary;
        self.acceptsMouseMovedEvents = YES;

        // Keep the overlay visible to screen sharing and recording tools.
        self.sharingType = NSWindowSharingReadOnly;
    }
    return self;
}

- (BOOL)canBecomeKeyWindow {
    return YES;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

@end

@interface ColorButton : NSButton
@property (nonatomic, strong, readonly) NSColor *color;
- (instancetype)initWithColor:(NSColor *)color frame:(NSRect)frame;
@end

@implementation ColorButton

- (instancetype)initWithColor:(NSColor *)color frame:(NSRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _color = color;
        self.title = @"";
        self.bordered = NO;
        [self setButtonType:NSButtonTypeToggle];
        self.wantsLayer = YES;
        self.layer.cornerRadius = frame.size.height / 2.0;
        self.layer.backgroundColor = color.CGColor;
        [self updateBorder];
    }
    return self;
}

- (void)setState:(NSControlStateValue)state {
    [super setState:state];
    [self updateBorder];
}

- (void)updateBorder {
    self.layer.borderWidth = self.state == NSControlStateValueOn ? 3.0 : 1.0;
    self.layer.borderColor = (self.state == NSControlStateValueOn
        ? NSColor.whiteColor
        : [NSColor.whiteColor colorWithAlphaComponent:0.35]).CGColor;
}

@end

@interface DraggableVisualEffectView : NSVisualEffectView
@end

@implementation DraggableVisualEffectView

- (BOOL)mouseDownCanMoveWindow {
    return YES;
}

@end

@interface ControlPanelWindow : NSPanel
@property (nonatomic, copy) void (^onDrawingToggle)(BOOL enabled);
@property (nonatomic, copy) void (^onScreenTargetChanged)(NSInteger targetTag);
@property (nonatomic, copy) void (^onColorChanged)(NSColor *color);
@property (nonatomic, copy) void (^onWidthChanged)(CGFloat width);
@property (nonatomic, copy) void (^onUndo)(void);
@property (nonatomic, copy) void (^onClear)(void);
@property (nonatomic, copy) void (^onQuit)(void);
- (void)setDrawingEnabled:(BOOL)enabled;
- (void)setScreenOptions:(NSArray<NSDictionary<NSString *, id> *> *)options selectedTag:(NSInteger)selectedTag;
@end

@implementation ControlPanelWindow {
    NSSegmentedControl *_drawModeControl;
    NSPopUpButton *_screenPopup;
    NSSlider *_widthSlider;
    NSTextField *_widthValueLabel;
    NSArray<ColorButton *> *_colorButtons;
}

- (instancetype)init {
    self = [super initWithContentRect:NSMakeRect(0, 0, 1110, 64)
                            styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                              backing:NSBackingStoreBuffered
                                defer:NO];
    if (self) {
        self.opaque = NO;
        self.backgroundColor = NSColor.clearColor;
        self.hasShadow = YES;
        self.movable = YES;
        self.movableByWindowBackground = YES;
        self.level = NSScreenSaverWindowLevel + 1;
        self.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
            NSWindowCollectionBehaviorFullScreenAuxiliary |
            NSWindowCollectionBehaviorIgnoresCycle |
            NSWindowCollectionBehaviorStationary;
        self.sharingType = NSWindowSharingReadOnly;
        [self buildUI];
    }
    return self;
}

- (BOOL)canBecomeKeyWindow {
    return NO;
}

- (BOOL)canBecomeMainWindow {
    return NO;
}

- (void)setDrawingEnabled:(BOOL)enabled {
    _drawModeControl.selectedSegment = enabled ? 0 : 1;
}

- (void)setScreenOptions:(NSArray<NSDictionary<NSString *, id> *> *)options selectedTag:(NSInteger)selectedTag {
    [_screenPopup removeAllItems];

    for (NSDictionary<NSString *, id> *option in options) {
        NSString *title = option[@"title"];
        NSNumber *tag = option[@"tag"];
        [_screenPopup addItemWithTitle:title];
        _screenPopup.lastItem.representedObject = tag;
    }

    for (NSMenuItem *item in _screenPopup.itemArray) {
        if ([item.representedObject integerValue] == selectedTag) {
            [_screenPopup selectItem:item];
            return;
        }
    }

    if (_screenPopup.numberOfItems > 0) {
        [_screenPopup selectItemAtIndex:0];
    }
}

- (void)buildUI {
    NSView *root = [[NSView alloc] initWithFrame:self.contentView.bounds];
    root.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSVisualEffectView *blur = [[DraggableVisualEffectView alloc] initWithFrame:root.bounds];
    blur.material = NSVisualEffectMaterialHUDWindow;
    blur.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    blur.state = NSVisualEffectStateActive;
    blur.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    blur.wantsLayer = YES;
    blur.layer.cornerRadius = 12.0;
    blur.layer.masksToBounds = YES;
    [root addSubview:blur];

    NSTextField *drawLabel = [self labelWithString:@"画笔" frame:NSMakeRect(16, 22, 36, 20)];
    [blur addSubview:drawLabel];

    _drawModeControl = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(56, 18, 96, 28)];
    _drawModeControl.segmentCount = 2;
    [_drawModeControl setLabel:@"打开" forSegment:0];
    [_drawModeControl setLabel:@"关闭" forSegment:1];
    [_drawModeControl setWidth:48 forSegment:0];
    [_drawModeControl setWidth:48 forSegment:1];
    _drawModeControl.trackingMode = NSSegmentSwitchTrackingSelectOne;
    _drawModeControl.target = self;
    _drawModeControl.action = @selector(drawingModeChanged:);
    [blur addSubview:_drawModeControl];

    [blur addSubview:[self dividerAtX:166]];

    NSTextField *screenLabel = [self labelWithString:@"屏幕" frame:NSMakeRect(184, 22, 36, 20)];
    [blur addSubview:screenLabel];

    _screenPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(224, 17, 250, 30) pullsDown:NO];
    _screenPopup.target = self;
    _screenPopup.action = @selector(screenTargetChanged:);
    [blur addSubview:_screenPopup];

    [blur addSubview:[self dividerAtX:490]];

    NSArray<NSColor *> *colors = @[
        NSColor.systemRedColor,
        NSColor.systemYellowColor,
        NSColor.systemGreenColor,
        NSColor.systemBlueColor,
        NSColor.whiteColor,
        NSColor.blackColor
    ];
    NSMutableArray<ColorButton *> *buttons = [NSMutableArray array];
    CGFloat colorX = 508;
    for (NSColor *color in colors) {
        ColorButton *button = [[ColorButton alloc] initWithColor:color frame:NSMakeRect(colorX, 20, 24, 24)];
        button.target = self;
        button.action = @selector(colorButtonClicked:);
        [blur addSubview:button];
        [buttons addObject:button];
        colorX += 32;
    }
    buttons.firstObject.state = NSControlStateValueOn;
    _colorButtons = buttons.copy;

    [blur addSubview:[self dividerAtX:710]];

    NSTextField *widthLabel = [self labelWithString:@"笔宽" frame:NSMakeRect(726, 22, 36, 20)];
    [blur addSubview:widthLabel];

    _widthSlider = [[NSSlider alloc] initWithFrame:NSMakeRect(766, 18, 118, 28)];
    _widthSlider.minValue = 2.0;
    _widthSlider.maxValue = 24.0;
    _widthSlider.doubleValue = 6.0;
    _widthSlider.target = self;
    _widthSlider.action = @selector(widthChanged:);
    [blur addSubview:_widthSlider];

    _widthValueLabel = [self labelWithString:@"6" frame:NSMakeRect(890, 22, 24, 20)];
    _widthValueLabel.alignment = NSTextAlignmentRight;
    _widthValueLabel.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium];
    [blur addSubview:_widthValueLabel];

    [blur addSubview:[self dividerAtX:926]];

    NSButton *undoButton = [self buttonWithTitle:@"撤销" frame:NSMakeRect(940, 18, 48, 28) action:@selector(undoClicked:)];
    NSButton *clearButton = [self buttonWithTitle:@"清空" frame:NSMakeRect(990, 18, 48, 28) action:@selector(clearClicked:)];
    NSButton *quitButton = [self buttonWithTitle:@"退出" frame:NSMakeRect(1040, 18, 48, 28) action:@selector(quitClicked:)];

    [blur addSubview:undoButton];
    [blur addSubview:clearButton];
    [blur addSubview:quitButton];

    self.contentView = root;
}

- (NSTextField *)labelWithString:(NSString *)string frame:(NSRect)frame {
    NSTextField *label = [NSTextField labelWithString:string];
    label.frame = frame;
    label.textColor = NSColor.whiteColor;
    label.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    return label;
}

- (NSView *)dividerAtX:(CGFloat)x {
    NSBox *divider = [[NSBox alloc] initWithFrame:NSMakeRect(x, 14, 1, 36)];
    divider.boxType = NSBoxSeparator;
    return divider;
}

- (NSButton *)buttonWithTitle:(NSString *)title frame:(NSRect)frame action:(SEL)action {
    NSButton *button = [[NSButton alloc] initWithFrame:frame];
    button.title = title;
    button.target = self;
    button.action = action;
    button.bezelStyle = NSBezelStyleRounded;
    button.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    return button;
}

- (void)drawingModeChanged:(id)sender {
    if (self.onDrawingToggle) {
        self.onDrawingToggle(_drawModeControl.selectedSegment == 0);
    }
}

- (void)screenTargetChanged:(id)sender {
    if (self.onScreenTargetChanged) {
        self.onScreenTargetChanged([_screenPopup.selectedItem.representedObject integerValue]);
    }
}

- (void)colorButtonClicked:(ColorButton *)sender {
    for (ColorButton *button in _colorButtons) {
        button.state = (button == sender) ? NSControlStateValueOn : NSControlStateValueOff;
    }
    if (self.onColorChanged) {
        self.onColorChanged(sender.color);
    }
}

- (void)widthChanged:(id)sender {
    NSInteger rounded = lround(_widthSlider.doubleValue);
    _widthSlider.doubleValue = rounded;
    _widthValueLabel.stringValue = [NSString stringWithFormat:@"%ld", (long)rounded];
    if (self.onWidthChanged) {
        self.onWidthChanged((CGFloat)rounded);
    }
}

- (void)undoClicked:(id)sender {
    if (self.onUndo) {
        self.onUndo();
    }
}

- (void)clearClicked:(id)sender {
    if (self.onClear) {
        self.onClear();
    }
}

- (void)quitClicked:(id)sender {
    if (self.onQuit) {
        self.onQuit();
    }
}

@end

static OSStatus ScreenBrushHandleHotKey(EventHandlerCallRef nextHandler, EventRef event, void *userData);

@interface ScreenBrushController : NSObject
- (void)start;
- (void)stop;
- (void)showControlPanel;
- (void)handleHotKey:(UInt32)hotKeyID;
@end

static OSStatus ScreenBrushHandleHotKey(EventHandlerCallRef nextHandler, EventRef event, void *userData) {
    EventHotKeyID hotKeyID;
    OSStatus status = GetEventParameter(event,
        kEventParamDirectObject,
        typeEventHotKeyID,
        NULL,
        sizeof(hotKeyID),
        NULL,
        &hotKeyID);

    if (status != noErr || hotKeyID.signature != ScreenBrushHotKeySignature) {
        return status;
    }

    ScreenBrushController *controller = (__bridge ScreenBrushController *)userData;
    [controller handleHotKey:hotKeyID.id];
    return noErr;
}

@implementation ScreenBrushController {
    NSMutableArray<OverlayWindow *> *_overlayWindows;
    NSMutableArray<DrawingCanvasView *> *_canvasViews;
    NSMutableArray<NSDictionary<NSString *, id> *> *_undoStack;
    ControlPanelWindow *_controlPanel;
    NSStatusItem *_statusItem;
    NSTimer *_badgeTimer;
    EventHandlerRef _hotKeyHandler;
    NSMutableArray<NSValue *> *_hotKeyRefs;
    NSColor *_color;
    CGFloat _strokeWidth;
    BOOL _drawingEnabled;
    NSInteger _screenTarget;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _overlayWindows = [NSMutableArray array];
        _canvasViews = [NSMutableArray array];
        _undoStack = [NSMutableArray array];
        _hotKeyRefs = [NSMutableArray array];
        _color = NSColor.systemRedColor;
        _strokeWidth = 6.0;
        _drawingEnabled = NO;
        _screenTarget = ScreenTargetAuto;
    }
    return self;
}

- (void)start {
    [self rebuildOverlays];
    [self buildControlPanel];
    [self buildStatusItem];
    [self registerHotKeys];
    [self updateDrawingMode];

    [NSNotificationCenter.defaultCenter addObserver:self
                                           selector:@selector(screenParametersDidChange:)
                                               name:NSApplicationDidChangeScreenParametersNotification
                                             object:nil];
}

- (void)stop {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [_badgeTimer invalidate];
    [self unregisterHotKeys];
    for (OverlayWindow *window in _overlayWindows) {
        [window close];
    }
    [_controlPanel close];
    if (_statusItem) {
        [NSStatusBar.systemStatusBar removeStatusItem:_statusItem];
    }
}

- (void)screenParametersDidChange:(NSNotification *)notification {
    [self rebuildOverlays];
    [self refreshScreenOptions];
    [self updateDrawingMode];
}

- (void)registerHotKeys {
    if (_hotKeyHandler != NULL) {
        return;
    }

    EventTypeSpec eventType = { kEventClassKeyboard, kEventHotKeyPressed };
    OSStatus handlerStatus = InstallApplicationEventHandler(
        &ScreenBrushHandleHotKey,
        1,
        &eventType,
        (__bridge void *)self,
        &_hotKeyHandler
    );

    if (handlerStatus != noErr) {
        NSLog(@"ScreenBrush failed to install hotkey handler: %d", handlerStatus);
        _hotKeyHandler = NULL;
        return;
    }

    UInt32 modifiers = optionKey;
    [self registerHotKeyWithID:ScreenBrushHotKeyToggleDrawing keyCode:kVK_ANSI_P modifiers:modifiers];
    [self registerHotKeyWithID:ScreenBrushHotKeyClear keyCode:kVK_ANSI_X modifiers:modifiers];
    [self registerHotKeyWithID:ScreenBrushHotKeyShowPanel keyCode:kVK_ANSI_O modifiers:modifiers];
}

- (void)registerHotKeyWithID:(UInt32)hotKeyID keyCode:(UInt32)keyCode modifiers:(UInt32)modifiers {
    EventHotKeyID eventHotKeyID;
    eventHotKeyID.signature = ScreenBrushHotKeySignature;
    eventHotKeyID.id = hotKeyID;

    EventHotKeyRef hotKeyRef = NULL;
    OSStatus status = RegisterEventHotKey(
        keyCode,
        modifiers,
        eventHotKeyID,
        GetApplicationEventTarget(),
        0,
        &hotKeyRef
    );

    if (status == noErr && hotKeyRef != NULL) {
        [_hotKeyRefs addObject:[NSValue valueWithPointer:hotKeyRef]];
    } else {
        NSLog(@"ScreenBrush failed to register hotkey %u: %d", hotKeyID, status);
    }
}

- (void)unregisterHotKeys {
    for (NSValue *value in _hotKeyRefs) {
        EventHotKeyRef hotKeyRef = (EventHotKeyRef)value.pointerValue;
        if (hotKeyRef != NULL) {
            UnregisterEventHotKey(hotKeyRef);
        }
    }
    [_hotKeyRefs removeAllObjects];

    if (_hotKeyHandler != NULL) {
        RemoveEventHandler(_hotKeyHandler);
        _hotKeyHandler = NULL;
    }
}

- (void)handleHotKey:(UInt32)hotKeyID {
    dispatch_async(dispatch_get_main_queue(), ^{
        switch (hotKeyID) {
            case ScreenBrushHotKeyToggleDrawing:
                [self toggleDrawingMode];
                break;
            case ScreenBrushHotKeyClear:
                [self clearAll];
                [self showControlPanel];
                [self showScreenBadgesTemporarily];
                break;
            case ScreenBrushHotKeyShowPanel:
                [self showControlPanel];
                [self showScreenBadgesTemporarily];
                break;
            default:
                break;
        }
    });
}

- (void)rebuildOverlays {
    for (OverlayWindow *window in _overlayWindows) {
        [window close];
    }
    [_overlayWindows removeAllObjects];
    [_canvasViews removeAllObjects];
    [_undoStack removeAllObjects];

    __weak typeof(self) weakSelf = self;
    for (NSScreen *screen in NSScreen.screens) {
        DrawingCanvasView *canvas = [[DrawingCanvasView alloc] initWithFrame:NSMakeRect(0, 0, screen.frame.size.width, screen.frame.size.height)];
        canvas.currentColor = _color;
        canvas.strokeWidth = _strokeWidth;
        canvas.screenBadgeText = [self badgeTextForScreen:screen];
        canvas.onStrokeCommitted = ^(DrawingCanvasView *committedCanvas, NSString *strokeID) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) {
                return;
            }
            [self->_undoStack addObject:@{@"canvas": committedCanvas, @"id": strokeID}];
        };

        OverlayWindow *window = [[OverlayWindow alloc] initWithScreen:screen canvas:canvas];
        [_canvasViews addObject:canvas];
        [_overlayWindows addObject:window];
        [window orderFrontRegardless];
    }

    [self showScreenBadgesTemporarily];
}

- (void)buildControlPanel {
    _controlPanel = [ControlPanelWindow new];

    __weak typeof(self) weakSelf = self;
    _controlPanel.onDrawingToggle = ^(BOOL enabled) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        self->_drawingEnabled = enabled;
        [self updateDrawingMode];
    };
    _controlPanel.onScreenTargetChanged = ^(NSInteger targetTag) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        self->_screenTarget = targetTag;
        [self updateDrawingMode];
        [self showScreenBadgesTemporarily];
    };
    _controlPanel.onColorChanged = ^(NSColor *color) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        self->_color = color;
        for (DrawingCanvasView *canvas in self->_canvasViews) {
            canvas.currentColor = color;
        }
    };
    _controlPanel.onWidthChanged = ^(CGFloat width) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) {
            return;
        }
        self->_strokeWidth = width;
        for (DrawingCanvasView *canvas in self->_canvasViews) {
            canvas.strokeWidth = width;
        }
    };
    _controlPanel.onUndo = ^{
        __strong typeof(weakSelf) self = weakSelf;
        [self undoLastStroke];
    };
    _controlPanel.onClear = ^{
        __strong typeof(weakSelf) self = weakSelf;
        [self clearAll];
    };
    _controlPanel.onQuit = ^{
        [NSApplication.sharedApplication terminate:nil];
    };

    [_controlPanel setDrawingEnabled:_drawingEnabled];
    [self refreshScreenOptions];
    [self positionControlPanel];
    [_controlPanel orderFrontRegardless];
}

- (void)buildStatusItem {
    _statusItem = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    _statusItem.button.title = @"画笔";

    NSMenu *menu = [NSMenu new];
    [menu addItem:[self menuItemWithTitle:@"显示控制面板  ⌥O" action:@selector(showControlPanelFromMenu:)]];
    [menu addItem:[self menuItemWithTitle:@"画笔打开/关闭  ⌥P" action:@selector(toggleDrawingModeFromMenu:)]];
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItem:[self menuItemWithTitle:@"清空屏幕  ⌥X" action:@selector(clearAllFromMenu:)]];
    [menu addItem:[self menuItemWithTitle:@"退出" action:@selector(quitFromMenu:)]];
    _statusItem.menu = menu;
}

- (NSMenuItem *)menuItemWithTitle:(NSString *)title action:(SEL)action {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title action:action keyEquivalent:@""];
    item.target = self;
    return item;
}

- (void)positionControlPanel {
    NSScreen *screen = NSScreen.mainScreen ?: NSScreen.screens.firstObject;
    if (!screen || !_controlPanel) {
        return;
    }

    NSRect visible = screen.visibleFrame;
    NSSize size = _controlPanel.frame.size;
    NSPoint origin = NSMakePoint(NSMidX(visible) - size.width / 2.0, NSMaxY(visible) - size.height - 16.0);
    [_controlPanel setFrameOrigin:origin];
}

- (void)refreshScreenOptions {
    if (!_controlPanel) {
        return;
    }

    NSMutableArray<NSDictionary<NSString *, id> *> *options = [NSMutableArray array];
    [options addObject:@{@"title": @"自动（鼠标所在）", @"tag": @(ScreenTargetAuto)}];

    for (NSScreen *screen in [self orderedScreens]) {
        [options addObject:@{
            @"title": [self optionTitleForScreen:screen],
            @"tag": @((NSInteger)[self displayIDForScreen:screen])
        }];
    }

    if (![self screenTargetIsAvailable:_screenTarget]) {
        _screenTarget = ScreenTargetAuto;
    }

    [_controlPanel setScreenOptions:options selectedTag:_screenTarget];
}

- (void)updateDrawingMode {
    for (NSUInteger index = 0; index < _overlayWindows.count; index++) {
        BOOL canvasCanDraw = _drawingEnabled && [self screenIndexIsWritable:index];
        _overlayWindows[index].ignoresMouseEvents = !canvasCanDraw;
        _canvasViews[index].drawingEnabled = canvasCanDraw;
    }
    [_controlPanel setDrawingEnabled:_drawingEnabled];
}

- (void)toggleDrawingMode {
    _drawingEnabled = !_drawingEnabled;
    [self updateDrawingMode];
    [self showControlPanel];
    [self showScreenBadgesTemporarily];
}

- (BOOL)screenTargetIsAvailable:(NSInteger)target {
    if (target == ScreenTargetAuto || target == ScreenTargetAll) {
        return YES;
    }

    for (NSScreen *screen in NSScreen.screens) {
        if ((NSInteger)[self displayIDForScreen:screen] == target) {
            return YES;
        }
    }

    return NO;
}

- (BOOL)screenIndexIsWritable:(NSUInteger)index {
    if (_screenTarget == ScreenTargetAuto || _screenTarget == ScreenTargetAll) {
        return YES;
    }

    if (index >= _overlayWindows.count) {
        return NO;
    }

    return (NSInteger)_overlayWindows[index].displayID == _screenTarget;
}

- (NSArray<NSScreen *> *)orderedScreens {
    return [NSScreen.screens sortedArrayUsingComparator:^NSComparisonResult(NSScreen *screenA, NSScreen *screenB) {
        NSRect frameA = screenA.frame;
        NSRect frameB = screenB.frame;

        if (NSMinX(frameA) < NSMinX(frameB)) {
            return NSOrderedAscending;
        }
        if (NSMinX(frameA) > NSMinX(frameB)) {
            return NSOrderedDescending;
        }
        if (NSMaxY(frameA) > NSMaxY(frameB)) {
            return NSOrderedAscending;
        }
        if (NSMaxY(frameA) < NSMaxY(frameB)) {
            return NSOrderedDescending;
        }
        return NSOrderedSame;
    }];
}

- (NSUInteger)screenNumberForScreen:(NSScreen *)targetScreen {
    NSArray<NSScreen *> *screens = [self orderedScreens];
    for (NSUInteger index = 0; index < screens.count; index++) {
        if ([self displayIDForScreen:screens[index]] == [self displayIDForScreen:targetScreen]) {
            return index + 1;
        }
    }
    return 0;
}

- (CGDirectDisplayID)displayIDForScreen:(NSScreen *)screen {
    return [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
}

- (NSString *)optionTitleForScreen:(NSScreen *)screen {
    NSUInteger screenNumber = [self screenNumberForScreen:screen];
    BOOL isMain = [self displayIDForScreen:screen] == [self displayIDForScreen:NSScreen.mainScreen];
    NSString *mainSuffix = isMain ? @" 主屏" : @"";
    NSString *orientation = screen.frame.size.height > screen.frame.size.width ? @"竖屏" : @"横屏";

    return [NSString stringWithFormat:@"屏幕 %lu %@ %@%@",
        (unsigned long)screenNumber,
        screen.localizedName,
        orientation,
        mainSuffix
    ];
}

- (NSString *)badgeTextForScreen:(NSScreen *)screen {
    NSUInteger screenNumber = [self screenNumberForScreen:screen];
    BOOL isMain = [self displayIDForScreen:screen] == [self displayIDForScreen:NSScreen.mainScreen];
    NSString *mainSuffix = isMain ? @" · 主屏" : @"";
    return [NSString stringWithFormat:@"屏幕 %lu · %@%@", (unsigned long)screenNumber, screen.localizedName, mainSuffix];
}

- (void)showScreenBadgesTemporarily {
    [_badgeTimer invalidate];
    for (NSUInteger index = 0; index < _canvasViews.count; index++) {
        BOOL shouldShowBadge = _screenTarget == ScreenTargetAuto || [self screenIndexIsWritable:index];
        NSScreen *screen = [self screenForDisplayID:_overlayWindows[index].displayID];
        NSString *baseText = screen ? [self badgeTextForScreen:screen] : _canvasViews[index].screenBadgeText;
        _canvasViews[index].screenBadgeText = (_screenTarget == ScreenTargetAuto)
            ? baseText
            : [NSString stringWithFormat:@"当前写入：%@", baseText];
        _canvasViews[index].screenBadgeVisible = shouldShowBadge;
    }

    _badgeTimer = [NSTimer scheduledTimerWithTimeInterval:4.0
                                                   target:self
                                                 selector:@selector(hideScreenBadges:)
                                                 userInfo:nil
                                                  repeats:NO];
}

- (void)hideScreenBadges:(NSTimer *)timer {
    for (DrawingCanvasView *canvas in _canvasViews) {
        canvas.screenBadgeVisible = NO;
    }
}

- (NSScreen *)screenForDisplayID:(CGDirectDisplayID)displayID {
    for (NSScreen *screen in NSScreen.screens) {
        if ([self displayIDForScreen:screen] == displayID) {
            return screen;
        }
    }
    return nil;
}

- (void)undoLastStroke {
    while (_undoStack.count > 0) {
        NSDictionary<NSString *, id> *entry = _undoStack.lastObject;
        [_undoStack removeLastObject];

        DrawingCanvasView *canvas = entry[@"canvas"];
        NSString *strokeID = entry[@"id"];
        if ([canvas removeStrokeWithID:strokeID]) {
            return;
        }
    }
}

- (void)clearAll {
    [_undoStack removeAllObjects];
    for (DrawingCanvasView *canvas in _canvasViews) {
        [canvas clearStrokes];
    }
}

- (void)showControlPanel {
    if (!_controlPanel) {
        [self buildControlPanel];
    }
    [self positionControlPanel];
    [_controlPanel orderFrontRegardless];
}

- (void)showControlPanelFromMenu:(id)sender {
    [self showControlPanel];
}

- (void)toggleDrawingModeFromMenu:(id)sender {
    [self toggleDrawingMode];
}

- (void)clearAllFromMenu:(id)sender {
    [self clearAll];
}

- (void)quitFromMenu:(id)sender {
    [NSApplication.sharedApplication terminate:nil];
}

@end

@interface AppDelegate : NSObject <NSApplicationDelegate>
@end

@implementation AppDelegate {
    ScreenBrushController *_controller;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    _controller = [ScreenBrushController new];
    [_controller start];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [_controller stop];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    [_controller showControlPanel];
    return YES;
}

@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [app run];
    }
    return 0;
}
