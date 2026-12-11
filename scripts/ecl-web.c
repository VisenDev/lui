#include <ecl/ecl.h>
#include <ecl/gc/gc.h>
#include <emscripten.h>
#include <math.h>

extern void init_lui_web(cl_object);

/* Separate argument frames permit synchronous, reentrant DOM callbacks. */
EM_JS(int, js_begin, (), { return LuiECL.frame([]); });
EM_JS(void, js_end, (int frame), { LuiECL.finish(frame); });
EM_JS(int, js_count, (int frame), { return LuiECL.frameValues(frame).length; });
EM_JS(int, js_execute, (int frame, int op), { return LuiECL.execute(frame, op); });
EM_JS(void, js_push, (int frame, int kind, double number, const void *data, int length), {
    let value;
    switch (kind) {
      case 0: value = null; break;
      case 1: value = undefined; break;
      case 2: value = false; break;
      case 3: value = true; break;
      case 4: value = number; break;
      case 5: case 6: {
        const bytes = kind === 5 ? 1 : 4;
        LuiECL.requireInvariant(Number.isInteger(length) && length >= 0 &&
          Number.isInteger(data) && data >= 0 && data % bytes === 0 &&
          data <= HEAPU8.length && length <= (HEAPU8.length - data) / bytes,
          'string buffer outside WebAssembly memory');
        const view = kind === 5 ? HEAPU8.subarray(data, data + length)
                               : HEAPU32.subarray(data >>> 2, (data >>> 2) + length);
        if (length <= 1024) {
          value = String.fromCodePoint(...view); break;
        }
        const parts = [];
        for (let i = 0; i < length; i += 1024)
          parts.push(String.fromCodePoint(...view.subarray(i, i + 1024)));
        value = parts.join(""); break;
      }
      case 7: value = LuiECL.get(number); break;
      case 8: case 9: value = LuiECL.root(number, kind === 9); break;
      default: throw new Error('LUI bridge: invalid outgoing value kind');
    }
    LuiECL.frameValues(frame).push(value);
});
EM_JS(int, js_kind, (int frame, int index), {
    return LuiECL.kind(LuiECL.frameValues(frame)[index]);
});
EM_JS(double, js_number, (int frame, int index), {
    return LuiECL.frameValues(frame)[index];
});
EM_JS(int, js_identity, (int frame, int index, int kind), {
    const value = LuiECL.frameValues(frame)[index];
    return kind === 8 ? LuiECL.rootIds.get(value) : LuiECL.retain(value);
});
EM_JS(int, js_string_length, (int frame, int index), {
    return Array.from(LuiECL.frameValues(frame)[index]).length;
});
EM_JS(void, js_string_copy, (int frame, int index, int *destination), {
    let offset = destination >>> 2;
    for (const character of LuiECL.frameValues(frame)[index])
      HEAPU32[offset++] = character.codePointAt(0);
});

static cl_object transport_id, reference_for, root_value, dispatch, release_root;
static cl_object constants[4];

static void initialize_bridge(void)
{
    if (transport_id) return;
    /* Interned symbols remain rooted by their packages. */
    cl_object package = ecl_find_package("LUI.BACKEND");
    transport_id = _ecl_intern("ECL-TRANSPORT-ID", package);
    reference_for = _ecl_intern("ECL-REFERENCE-FOR", package);
    root_value = _ecl_intern("ECL-ROOT-VALUE", package);
    dispatch = _ecl_intern("ECL-DISPATCH", package);
    release_root = _ecl_intern("ECL-RELEASE-ROOT", package);
    constants[0] = ecl_make_keyword("NULL");
    constants[1] = ecl_make_keyword("UNDEFINED");
    constants[2] = ecl_make_keyword("FALSE");
    constants[3] = ecl_make_keyword("TRUE");
}

static void push_value(int frame, cl_object value)
{
    if (value == ECL_NIL) { js_push(frame, 0, 0, NULL, 0); return; }
    for (int i = 0; i < 4; i++)
        if (value == constants[i]) { js_push(frame, i, 0, NULL, 0); return; }
    if (ECL_STRINGP(value)) {
        if (ECL_BASE_STRING_P(value))
            js_push(frame, 5, 0, value->base_string.self, ecl_length(value));
        else
            js_push(frame, 6, 0, value->string.self, ecl_length(value));
    } else if (ECL_REAL_TYPE_P(ecl_t_of(value))) {
        js_push(frame, 4, ecl_to_double(value), NULL, 0);
    } else {
        int id = ecl_to_int(cl_funcall(2, transport_id, value));
        js_push(frame, id >= 0 ? 7 : (cl_functionp(value) == ECL_NIL ? 8 : 9),
                id >= 0 ? id : -id, NULL, 0);
    }
}

static cl_object read_value(int frame, int index, int kind)
{
    if (kind < 0 || kind > 8 || kind == 6)
        FEerror("Invalid browser value kind: ~D", 1, ecl_make_fixnum(kind));
    if (kind < 4) return constants[kind];
    if (kind == 4) {
        double number = js_number(frame, index);
        if (number >= MOST_NEGATIVE_FIXNUM && number <= MOST_POSITIVE_FIXNUM &&
            floor(number) == number) return ecl_make_fixnum((cl_fixnum)number);
        return ecl_make_double_float(number);
    }
    if (kind == 5) {
        cl_object string = ecl_alloc_simple_extended_string(js_string_length(frame, index));
        js_string_copy(frame, index, string->string.self);
        return string;
    }
    int id = js_identity(frame, index, kind);
    if (kind == 8) return cl_funcall(2, root_value, ecl_make_fixnum(id));
    return cl_funcall(2, reference_for, ecl_make_fixnum(id));
}

cl_object lui_js_operation(int op, cl_object arguments)
{
    initialize_bridge();
    int frame = js_begin();
    cl_object result = ECL_NIL;
    ECL_UNWIND_PROTECT_BEGIN(ecl_process_env()) {
        for (cl_object rest = arguments; rest != ECL_NIL; rest = ECL_CONS_CDR(rest))
            push_value(frame, ECL_CONS_CAR(rest));
        /* Return the result kind with the status, avoiding another JS crossing. */
        int status = js_execute(frame, op);
        result = read_value(frame, 0, status & 15);
        if (status & 16) FEerror("Browser operation failed: ~A", 1, result);
    } ECL_UNWIND_PROTECT_EXIT {
        js_end(frame);
    } ECL_UNWIND_PROTECT_END;
    return result;
}

EMSCRIPTEN_KEEPALIVE
int lui_callback(int id, int frame)
{
    initialize_bridge();
    cl_object arguments = ECL_NIL;
    for (int i = js_count(frame) - 1; i >= 0; i--)
        arguments = ecl_cons(read_value(frame, i, js_kind(frame, i)), arguments);
    return cl_funcall(3, dispatch, ecl_make_fixnum(id), arguments) != ECL_NIL;
}

EMSCRIPTEN_KEEPALIVE
void lui_release(int id)
{
    initialize_bridge();
    cl_funcall(2, release_root, ecl_make_fixnum(id));
}

int main(int argc, char **argv)
{
    cl_boot(argc, argv);
    /* Amortize tracing over transient frame allocations; explicit GC is unchanged. */
    GC_set_min_bytes_allocd(8 * 1024 * 1024);
    ecl_init_module(NULL, init_lui_web);
    return 0; /* Emscripten keeps the runtime alive for browser callbacks. */
}
