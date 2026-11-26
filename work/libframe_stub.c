/* Stub providers for RenderService frame-trace symbols that the donor image
 * resolves from libframe_trace_intf, but which are not available in the lab
 * chroot. Without them the loader crashes inside ld-musl on first lazy bind
 * when librender_service_client creates a surface node.
 *
 * These are no-ops: frame tracing is diagnostics only.
 */
static unsigned long collector_storage[8];

void *frame_collector_get_instance(void)
    __asm__("_ZN4OHOS5Rosen14FrameCollector11GetInstanceEv");
void *frame_collector_get_instance(void)
{
    return (void *)collector_storage;
}

void frame_collector_mark_event(const void *type, long time)
    __asm__("_ZN4OHOS5Rosen14FrameCollector14MarkFrameEventERKNS0_14FrameEventTypeEl");
void frame_collector_mark_event(const void *type, long time)
{
    (void)type;
    (void)time;
}

void frame_collector_set_repaint_callback(void *callback)
    __asm__("_ZN4OHOS5Rosen14FrameCollector18SetRepaintCallbackENSt3__h8functionIFvvEEE");
void frame_collector_set_repaint_callback(void *callback)
{
    (void)callback;
}

void frame_painter_ctor(void *self, void *collector)
    __asm__("_ZN4OHOS5Rosen12FramePainterC1ERNS0_14FrameCollectorE");
void frame_painter_ctor(void *self, void *collector)
{
    (void)self;
    (void)collector;
}

void frame_painter_draw(void *self, void *canvas)
    __asm__("_ZN4OHOS5Rosen12FramePainter4DrawERNS0_7Drawing6CanvasE");
void frame_painter_draw(void *self, void *canvas)
{
    (void)self;
    (void)canvas;
}

/* The libc frame registration helpers are absent in this musl build; provide
 * inert definitions so relocations resolve. */
void __register_frame_info(void *begin, void *object)
{
    (void)begin;
    (void)object;
}

void __deregister_frame_info(void *begin)
{
    (void)begin;
}

void __at_fini(void)
{
}