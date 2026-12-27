/* Browser bridge for the optional lui/files module. */
#include <ecl/ecl.h>
#include <emscripten.h>

EM_JS(double, files_web_operation, (int code, double value, const char *text), {
    return LuiFiles.operation(code, value, UTF8ToString(text));
});
EM_JS(int, files_result_length, (), {
    return Array.from(LuiFiles.result).length;
});
EM_JS(void, files_result_copy, (ecl_character *target), {
    let offset = target >>> 2;
    for (const character of LuiFiles.result) HEAPU32[offset++] = character.codePointAt(0);
});
EM_JS(int, files_web_rename, (const char *source, const char *target), {
    return LuiFiles.rename(UTF8ToString(source), UTF8ToString(target));
});
cl_object files_web_text(void) {
    cl_object result = ecl_alloc_simple_extended_string(files_result_length());
    files_result_copy(result->string.self);
    return result;
}
