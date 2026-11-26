#include "oh_abi.h"
/* H7 NativeWindow submit probe, derived from the verified RS client.
 * Minimal H7 RenderService client: create a surface node, attach it to display 0,
 * pull the RSSurface out and ask for a frame through its vtable.
 *
 * ABI notes gathered from BootAnimation (see outputs/reports/H7-DISPLAY-ROUND4):
 *   RSSurfaceNode::Create(config*, type=3, true, false, &shared_ptr<RSUIContext>, sret)
 *   RSSurface::RequestFrame = vtable +0x20  (sret frame, args w, h, 0, 1, 0)
 *   RSSurface::FlushFrame   = vtable +0x28  (args frame, 0)
 *
 * Everything is printed so a fail-stop points at the exact step.
 */
extern "C" int printf(const char *, ...);
extern "C" int fflush(void *);
extern "C" int usleep(unsigned int);
extern "C" int __libc_start_main(int (*)(int, char **), int, char **,
                                 void *, void *, void *);

extern "C" void *RsGetInstance()
    asm("_ZN4OHOS5Rosen12RSInterfaces11GetInstanceEv");
extern "C" void RsGetConnectToRenderToken()
    asm("_ZN4OHOS5Rosen12RSInterfaces23GetConnectToRenderTokenEm");
extern "C" void RsUIDirectorCreate()
    asm("_ZN4OHOS5Rosen12RSUIDirector6CreateENS_4sptrINS_13IRemoteObjectEEENSt3__h10shared_ptrINS0_11RSUIContextEEE");
extern "C" void RsUIDirectorGetContext()
    asm("_ZNK4OHOS5Rosen12RSUIDirector14GetRSUIContextEv");
extern "C" void RsSurfaceNodeCreate()
    asm("_ZN4OHOS5Rosen13RSSurfaceNode6CreateERKNS0_19RSSurfaceNodeConfigENS0_17RSSurfaceNodeTypeEbbNSt3__h10shared_ptrINS0_11RSUIContextEEE");
extern "C" void RsSurfaceOhosGlCtor(void *, void *)
    asm("_ZN4OHOS5Rosen15RSSurfaceOhosGlC1ERKNS_4sptrINS_7SurfaceEEE");
extern "C" int RsProducerSurfaceRequestBuffer(void *, void *, void *, void *)
    asm("_ZN4OHOS15ProducerSurface13RequestBufferERNS_4sptrINS_13SurfaceBufferEEERNS1_INS_9SyncFenceEEERNS_19BufferRequestConfigE");
extern "C" void RsDisplayNodeCreate()
    asm("_ZN4OHOS5Rosen13RSDisplayNode6CreateERKNS0_19RSDisplayNodeConfigENSt3__h10shared_ptrINS0_11RSUIContextEEE");
extern "C" void RsRenderContextCreate() asm("_ZN4OHOS5Rosen13RenderContext6CreateEv");
extern "C" void RsSurfaceOhosSetRenderContext(void *, void *)
    asm("_ZN4OHOS5Rosen13RSSurfaceOhos16SetRenderContextENSt3__h10shared_ptrINS0_13RenderContextEEE");
extern "C" void *RsSurfaceNodeGetSurface(void *)
    asm("_ZNK4OHOS5Rosen13RSSurfaceNode10GetSurfaceEv");
extern "C" void *RsTxnProxyGetInstance()
    asm("_ZN4OHOS5Rosen18RSTransactionProxy11GetInstanceEv");
extern "C" void RsTxnProxyFlush(void *, unsigned long, void *, unsigned char, unsigned long)
    asm("_ZN4OHOS5Rosen18RSTransactionProxy24FlushImplicitTransactionEmRKNSt3__h12basic_stringIcNS2_11char_traitsIcEENS2_9allocatorIcEEEEbm");
extern "C" void RsNodeSetVisible(void *, unsigned char)
    asm("_ZN4OHOS5Rosen6RSNode10SetVisibleEb");
extern "C" void RsNodeSetPositionZ(void *, float)
    asm("_ZN4OHOS5Rosen6RSNode12SetPositionZEf");
extern "C" void RsNodeSetBounds(void *, float, float, float, float)
    asm("_ZN4OHOS5Rosen6RSNode9SetBoundsEffff");
extern "C" void RsNodeSetFrame(void *, float, float, float, float)
    asm("_ZN4OHOS5Rosen6RSNode8SetFrameEffff");
extern "C" void RsNodeSetBackgroundColor(void *, unsigned int)
    asm("_ZN4OHOS5Rosen6RSNode18SetBackgroundColorEj");
extern "C" void RsUIDirectorSendMessages()
    asm("_ZN4OHOS5Rosen12RSUIDirector12SendMessagesEv");
extern "C" void RsSurfaceNodeAttachToDisplay()
    asm("_ZN4OHOS5Rosen13RSSurfaceNode15AttachToDisplayEm");
extern "C" void *RsSurfaceExtract(void *node_sp)
    asm("_ZN4OHOS5Rosen18RSSurfaceExtractor16ExtractRSSurfaceENSt3__h10shared_ptrINS0_13RSSurfaceNodeEEE");


struct NativeRegion { void *rects; int32_t rectNumber; };
extern "C" void *OH_NativeWindow_CreateNativeWindow(void *);
extern "C" void OH_NativeWindow_DestroyNativeWindow(void *);
extern "C" int OH_NativeWindow_NativeWindowHandleOpt(void *, int, ...);
extern "C" int OH_NativeWindow_NativeWindowRequestBuffer(void *, void **, int *);
extern "C" int OH_NativeWindow_NativeWindowFlushBuffer(void *, void *, int, NativeRegion);
extern "C" int OH_NativeWindow_NativeWindowAbortBuffer(void *, void *);
extern "C" const BufferHandle *OH_NativeWindow_GetBufferHandleFromNative(void *);
extern "C" int OH_NativeBuffer_FromNativeWindowBuffer(void *, void **);
extern "C" int OH_NativeBuffer_Map(void *, void **);
extern "C" int OH_NativeBuffer_Unmap(void *);
extern "C" int close(int);

/* x8 = out, x0..x1 args, branch to fn (x2) or (x3) */
extern "C" void CallSret1(void *self, void *out, void *fn);
asm(".global CallSret1\n"
    "CallSret1:\n"
    "  mov x8, x1\n"
    "  br x2\n");

extern "C" void CallSret2(void *self, unsigned long arg1, void *out, void *fn);
asm(".global CallSret2\n"
    "CallSret2:\n"
    "  mov x8, x2\n"
    "  br x3\n");

extern "C" void CallDirectorCreate(void *token, void *context, void *out, void *fn);
asm(".global CallDirectorCreate\n"
    "CallDirectorCreate:\n"
    "  mov x8, x2\n"
    "  br x3\n");

extern "C" void CallSurfaceNodeCreate(void *config, unsigned long type,
                                      unsigned long first, unsigned long second,
                                      void *context, void *out, void *fn);
asm(".global CallSurfaceNodeCreate\n"
    "CallSurfaceNodeCreate:\n"
    "  mov x8, x5\n"
    "  br x6\n");

/* The real RequestFrame trampoline: x0=surface, x1=w, x2=h, x3=0, x4=1, x5=0,
 * x8=out, then branch to fn in x6. */
extern "C" void CallRequestFrame(void *surface, unsigned long width,
                                 unsigned long height, void *out, void *fn);
asm(".global CallRequestFrame\n"
    "CallRequestFrame:\n"
    "  mov x6, x4\n"
    "  mov x8, x3\n"
    "  mov x3, #0\n"
    "  mov x4, #1\n"
    "  mov x5, #0\n"
    "  br x6\n");

static unsigned long surface_vtable_slot(void *surface, unsigned long index)
{
    void **vtable = *(void ***)surface;
    return (unsigned long)vtable[index];
}

static int Run(int argc, char **argv)
{
    (void)argc;
    (void)argv;

    void *interfaces = RsGetInstance();
    printf("STEP interfaces=%p\n", interfaces);
    fflush(nullptr);
    if (!interfaces) return 10;

    unsigned long token[2] = {0, 0};
    CallSret2(interfaces, 0, token, (void *)&RsGetConnectToRenderToken);
    printf("STEP token=%lx %lx\n", token[0], token[1]);
    fflush(nullptr);
    if (!token[0]) return 11;

    unsigned long context_empty[2] = {0, 0};
    unsigned long director[2] = {0, 0};
    CallDirectorCreate((void *)token, context_empty, director,
                       (void *)&RsUIDirectorCreate);
    printf("STEP director=%lx %lx f78=%lx f80=%lx\n", director[0], director[1],
           director[0] ? *(unsigned long *)((char *)director[0] + 0x78) : 0UL,
           director[0] ? *(unsigned long *)((char *)director[0] + 0x80) : 0UL);
    fflush(nullptr);
    if (!director[0]) return 12;

    unsigned long ui_context[2] = {0, 0};
    CallSret1((void *)director[0], ui_context, (void *)&RsUIDirectorGetContext);
    printf("STEP ui_context=%lx %lx\n", ui_context[0], ui_context[1]);
    fflush(nullptr);
    if (!ui_context[0]) return 13;

    /* BootAnimation first creates an RSDisplayNode and puts it in the tree; the
       surface node is only composited (and gets its buffer producer) afterwards. */
    unsigned long display_config[4] = {0, 0, 0, 0};
    unsigned long display_node[2] = {0, 0};
    CallSret2((void *)display_config, (unsigned long)ui_context, display_node,
              (void *)&RsDisplayNodeCreate);
    printf("STEP display_node=%lx %lx\n", display_node[0], display_node[1]);
    fflush(nullptr);
    if (display_node[0]) {
        ((void (*)(void *))RsUIDirectorSendMessages)((void *)director[0]);
        printf("STEP display_sent\n");
        fflush(nullptr);
    }

    unsigned char config[0x60];
    for (unsigned long i = 0; i < sizeof(config); ++i) config[i] = 0;
    /* libc++ short string: the LSB of the first byte is the long-mode flag, so an
       empty short string is all zeros. 0x01 would mean long mode with a null
       data pointer, which crashed inside RSSurfaceNode::Create. */
    config[0x30] = 0x00; /* isSync = false */

    unsigned long node[2] = {0, 0};
    CallSurfaceNodeCreate(config, 3, 1, 0, ui_context, node,
                          (void *)&RsSurfaceNodeCreate);
    printf("STEP node=%lx %lx\n", node[0], node[1]);
    fflush(nullptr);
    if (!node[0]) return 14;

    RsNodeSetVisible((void *)node[0], 1);
    RsNodeSetPositionZ((void *)node[0], 0.0f);
    RsNodeSetBounds((void *)node[0], 0.0f, 0.0f, 1600.0f, 2560.0f);
    RsNodeSetFrame((void *)node[0], 0.0f, 0.0f, 1600.0f, 2560.0f);
    RsNodeSetBackgroundColor((void *)node[0], 0xFF000000u);
    printf("STEP bounds=done\n");
    fflush(nullptr);

    ((void (*)(void *, unsigned long))RsSurfaceNodeAttachToDisplay)((void *)node[0], 0);
    printf("STEP attach=done\n");
    fflush(nullptr);

    /* Flush the UI director command queue so the server actually creates the
       node/surface producer before we ask for a frame. */
    ((void (*)(void *))RsUIDirectorSendMessages)((void *)director[0]);
    printf("STEP send_messages=done\n");
    fflush(nullptr);

    /* Node commands sit in the implicit transaction; flush it through the
       transaction proxy so the server actually receives CreateNode. */
    {
        void *proxy = RsTxnProxyGetInstance();
        printf("STEP txn_proxy=%p\n", proxy);
        fflush(nullptr);
        if (proxy) {
            unsigned char empty_string[24] = {0};
            RsTxnProxyFlush(proxy, 0, empty_string, 0, 0);
            printf("STEP txn_flush=done\n");
            fflush(nullptr);
        }
    }



    /* GetSurface() also returns through sret; calling it first forces the node
       to create its Surface, which RSSurfaceOhosGl's constructor needs. */
    unsigned long node_surface[2] = {0, 0};
    CallSret1((void *)node[0], node_surface, (void *)&RsSurfaceNodeGetSurface);
    printf("STEP node_surface=%lx ctrl=%lx vtable=%lx\n", node_surface[0],
           node_surface[1], node_surface[0] ? *(unsigned long *)node_surface[0] : 0UL);
    fflush(nullptr);

    if (!node_surface[0]) return 15;
    void *window = OH_NativeWindow_CreateNativeWindow(node_surface);
    printf("NATIVE_WINDOW create=%p\n", window);
    fflush(nullptr);
    if (!window) return 40;
    int geometry = OH_NativeWindow_NativeWindowHandleOpt(window, 0, 1600, 2560);
    int format = OH_NativeWindow_NativeWindowHandleOpt(window, 3, 12);
    int usage = OH_NativeWindow_NativeWindowHandleOpt(window, 5, 0x10bULL);
    int timeout = OH_NativeWindow_NativeWindowHandleOpt(window, 10, 3000);
    printf("NATIVE_WINDOW config geometry=%d format=%d usage=%d timeout=%d\n",
           geometry, format, usage, timeout);
    fflush(nullptr);
    if (geometry || format || usage || timeout) return 41;
    int completed = 0;
    for (int index = 0; index < 2; ++index) {
        void *buffer = nullptr;
        int fence = -1;
        printf("NATIVE_WINDOW request_enter frame=%d\n", index);
        fflush(nullptr);
        int requested = OH_NativeWindow_NativeWindowRequestBuffer(window, &buffer, &fence);
        printf("NATIVE_WINDOW request frame=%d rc=%d buffer=%p fence=%d\n",
               index, requested, buffer, fence);
        fflush(nullptr);
        if (requested || !buffer) break;
        // Freshly allocated buffers are initialized by the VDI. This probe
        // checks transport; it does not claim to render a system page.
        const BufferHandle *handle = OH_NativeWindow_GetBufferHandleFromNative(buffer);
        if (!handle) { OH_NativeWindow_NativeWindowAbortBuffer(window, buffer); break; }
        printf("NATIVE_WINDOW handle frame=%d fd=%d width=%d height=%d stride=%d size=%d format=%d addr=%p usage=%llx\n",
               index, handle->fd, handle->width, handle->height, handle->stride,
               handle->size, handle->format, handle->virAddr, (unsigned long long)handle->usage);
        void *native = nullptr;
        int converted = OH_NativeBuffer_FromNativeWindowBuffer(buffer, &native);
        void *mapped = nullptr;
        int mapped_rc = native ? OH_NativeBuffer_Map(native, &mapped) : -1;
        printf("NATIVE_WINDOW map frame=%d convert=%d rc=%d addr=%p\n",
               index, converted, mapped_rc, mapped);
        if (mapped_rc == 0 && mapped) {
            int unmap = OH_NativeBuffer_Unmap(native);
            printf("NATIVE_WINDOW unmap frame=%d rc=%d\n", index, unmap);
        }
        if (fence >= 0) { close(fence); fence = -1; }
        NativeRegion region{nullptr, 0};
        int flushed = OH_NativeWindow_NativeWindowFlushBuffer(window, buffer, -1, region);
        printf("NATIVE_WINDOW flush frame=%d rc=%d\n", index, flushed);
        fflush(nullptr);
        if (flushed) break;
        ++completed;
        usleep(200000);
    }
    usleep(1000000);
    OH_NativeWindow_DestroyNativeWindow(window);
    printf("NATIVE_WINDOW completed=%d\n", completed);
    fflush(nullptr);
    return completed == 2 ? 0 : 42;
}

extern "C" void runtime_start(unsigned long *stack)
{
    __libc_start_main(Run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}