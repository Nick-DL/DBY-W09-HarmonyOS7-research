/* Minimal H7 RenderService client: create a surface node, attach it to display 0,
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

    /* ExtractRSSurface returns a 16-byte pair through sret (x8), not x0. */
    unsigned long surface_pair[2] = {0, 0};
    CallSret1(node, surface_pair, (void *)&RsSurfaceExtract);
    void *surface = (void *)surface_pair[0];
    printf("STEP surface=%p ctrl=%lx\n", surface, surface_pair[1]);
    fflush(nullptr);
    if (!surface) return 15;

    unsigned long vtable = *(unsigned long *)surface;
    printf("STEP slots 6..12 = %lx %lx %lx %lx %lx %lx %lx\n",
           surface_vtable_slot(surface, 6), surface_vtable_slot(surface, 7),
           surface_vtable_slot(surface, 8), surface_vtable_slot(surface, 9),
           surface_vtable_slot(surface, 10), surface_vtable_slot(surface, 11),
           surface_vtable_slot(surface, 12));
    fflush(nullptr);
    printf("STEP vtable=%lx request=%lx flush=%lx\n", vtable,
           surface_vtable_slot(surface, 4), surface_vtable_slot(surface, 5));
    fflush(nullptr);

    unsigned long frame_pair[2] = {0, 0};

    /* RequestFrame first asks vtable[9] for the producer/buffer handle and
       bails out when it comes back null; probe that slot explicitly. */
    unsigned long producer[2] = {0, 0};
    CallSret1(surface, producer, (void *)surface_vtable_slot(surface, 9));
    printf("STEP vtable9=%lx ctrl=%lx\n", producer[0], producer[1]);
    fflush(nullptr);

    /* The GL surface needs a render context before it can hand out a frame;
       BootAnimation does exactly this in InitRsSurface(). */
    unsigned long render_ctx[2] = {0, 0};
    CallSret1(0, render_ctx, (void *)&RsRenderContextCreate);
    printf("STEP render_ctx=%lx %lx\n", render_ctx[0], render_ctx[1]);
    fflush(nullptr);
    if (render_ctx[0]) {
        RsSurfaceOhosSetRenderContext(surface, render_ctx);
        printf("STEP set_render_ctx=done\n");
        fflush(nullptr);
    }

    {
        unsigned long field_rc = *(unsigned long *)((char *)surface + 0x38);
        unsigned long field_win = *(unsigned long *)((char *)surface + 0x40);
        unsigned long field_q = *(unsigned long *)((char *)surface + 0x48);
        printf("STEP fields rc=%lx win=%lx q=%lx\n", field_rc, field_win, field_q);
        fflush(nullptr);
        if (!field_win && node_surface[0]) {
            /* The node already owns a Surface; re-init the RSSurface with it. */
            RsSurfaceOhosGlCtor(surface, node_surface);
            printf("STEP reinit_done win=%lx\n",
                   *(unsigned long *)((char *)surface + 0x40));
            fflush(nullptr);
        }
    }

    /* The node's Surface is a ProducerSurface (its vptr is _ZTV ProducerSurface
       + 0x10), so request a buffer the native way. */
    {
        unsigned long buffer_sptr = 0;
        unsigned long fence_sptr = 0;
        unsigned char request_config[0x40];
        for (unsigned long i = 0; i < sizeof(request_config); ++i) request_config[i] = 0;
        *(int *)(request_config + 0) = 1600;   /* width  */
        *(int *)(request_config + 4) = 2560;   /* height */
        *(int *)(request_config + 8) = 0;      /* strideAlignment */
        *(int *)(request_config + 12) = 3;     /* format RGBA_8888 */
        *(unsigned long long *)(request_config + 16) = 0; /* usage */
        *(int *)(request_config + 24) = 3000;  /* timeout ms (0 would block forever) */
        int rc = RsProducerSurfaceRequestBuffer((void *)node_surface[0], &buffer_sptr,
                                                &fence_sptr, request_config);
        printf("STEP request_buffer rc=%d hb=%lx fence=%lx\n", rc, buffer_sptr, fence_sptr);
        fflush(nullptr);
    }

    /* Build our own RSSurfaceOhosGl straight from the node's Surface: the one
       returned by ExtractRSSurface was constructed before the surface existed. */
    {
        static unsigned char own_object[0x400];
        for (unsigned long i = 0; i < sizeof(own_object); ++i) own_object[i] = 0;
        RsSurfaceOhosGlCtor(own_object, node_surface);
        unsigned long own_win = *(unsigned long *)(own_object + 0x40);
        unsigned long own_rc = *(unsigned long *)(own_object + 0x38);
        printf("STEP own_surface win=%lx rc=%lx\n", own_win, own_rc);
        fflush(nullptr);
        if (own_win) {
            unsigned long own_ctx[2] = {0, 0};
            CallSret1(0, own_ctx, (void *)&RsRenderContextCreate);
            if (own_ctx[0]) {
                RsSurfaceOhosSetRenderContext(own_object, own_ctx);
            }
            unsigned long own_vtable = *(unsigned long *)own_object;
            unsigned long own_frame[2] = {0, 0};
            CallRequestFrame(own_object, 1600, 2560, (void *)own_frame,
                             (void *)((unsigned long *)own_vtable)[4]);
            printf("STEP own_frame=%lx %lx\n", own_frame[0], own_frame[1]);
            fflush(nullptr);
            if (own_frame[0]) {
                ((void (*)(void *, unsigned long, unsigned long))
                    ((unsigned long *)own_vtable)[5])(own_object, own_frame[0], 0);
                printf("STEP own_flushed\n");
                fflush(nullptr);
            }
        }
    }

    unsigned long rc_check[2] = {0, 0};
    CallSret1(surface, rc_check, (void *)surface_vtable_slot(surface, 9));
    printf("STEP rc_after=%lx %lx\n", rc_check[0], rc_check[1]);
    fflush(nullptr);

    /* Give the server a moment to process the node/attach transaction. */
    usleep(300000);
    CallRequestFrame(surface, 1600, 2560, (void *)frame_pair,
                     (void *)surface_vtable_slot(surface, 4));
    printf("STEP frame=%lx ctrl=%lx\n", frame_pair[0], frame_pair[1]);
    fflush(nullptr);
    if (!frame_pair[0]) return 16;

    ((void (*)(void *, unsigned long, unsigned long))surface_vtable_slot(surface, 5))(
        surface, frame_pair[0], 0);
    printf("STEP flushed\n");
    fflush(nullptr);
    return 0;
}

extern "C" void runtime_start(unsigned long *stack)
{
    __libc_start_main(Run, stack[0], (char **)(stack + 1), 0, 0, 0);
    __builtin_trap();
}