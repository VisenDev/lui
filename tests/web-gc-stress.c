/* Test-only allocation pressure, enabled after the browser app has started.
 * Collecting between frames cannot expose unrooted temporaries inside painters. */
#include <ecl/ecl.h>
#include <ecl/gc/gc.h>
#include <emscripten.h>

static int enabled, collecting;
static unsigned calls, collections;
extern cl_object __real_ecl_cons(cl_object, cl_object);

EMSCRIPTEN_KEEPALIVE void lui_gc_stress_enable(void)
{
    calls = collections = 0;
    enabled = 1;
}

EMSCRIPTEN_KEEPALIVE unsigned lui_gc_stress_collections(void)
{
    return collections;
}

cl_object __wrap_ecl_cons(cl_object car, cl_object cdr)
{
    /* Lisp finalizers also allocate; do not recursively force collection. */
    if (enabled && !collecting && ++calls % 257 == 0) {
        ++collections;
        collecting = 1;
        GC_gcollect();
        collecting = 0;
    }
    return __real_ecl_cons(car, cdr);
}
