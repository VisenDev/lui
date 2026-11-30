/* Demo-owned browser I/O. No LUI backend internals are required. */
#include <ecl/ecl.h>
#include <emscripten.h>
#include <stdlib.h>

EM_JS(double, daw_web_operation, (int code, double value, const char *text), {
    return DawWeb.operation(code, value, UTF8ToString(text));
});
EM_JS(char *, daw_result, (), {
    const bytes = new TextEncoder().encode(DawWeb.result);
    const pointer = _malloc(bytes.length + 1);
    HEAPU8.set(bytes, pointer); HEAPU8[pointer + bytes.length] = 0;
    return pointer;
});
EM_JS(int, daw_queue, (int device, float *data, int count), {
    return DawWeb.queue(device, HEAPF32.subarray(data >>> 2, (data >>> 2) + count));
});
cl_object daw_web_text(void) {
    char *text = daw_result();
    cl_object result = ecl_make_simple_base_string(text, -1);
    free(text);
    return result;
}
int daw_web_queue(int device, cl_object samples) {
    if (!ECL_VECTORP(samples) || ecl_array_elttype(samples) != ecl_aet_sf)
        return -1;
    /* AudioBuffer.copyToChannel copies synchronously. Do not box each sample
       (which can trigger Lisp GC) or keep a pointer beyond this call. */
    return daw_queue(device, samples->vector.self.sf, samples->vector.fillp);
}
