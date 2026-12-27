// Browser file services for the optional lui/files module.
var LuiFiles = (() => {
  let picker, fileStatus = 0, uploadId = 0;
  const api = {result: ''};
  function fail(error) { api.result = String(error.message || error); return -1; }
  function finishFile(status, result = '') {
    fileStatus = status; api.result = result;
    if (picker) { picker.remove(); picker = null; }
  }
  function chooseFile(open, path) {
    fileStatus = 0;
    if (!open) {
      const name = path.split('/').pop().replace(/[^a-zA-Z0-9._-]/g, '_') || 'Untitled.lisp';
      FS.mkdirTree('/downloads');
      finishFile(1, '/downloads/' + name);
      return;
    }
    picker = document.createElement('input');
    picker.type = 'file'; picker.accept = '.' + path.split('.').pop(); picker.hidden = true;
    picker.addEventListener('cancel', () => finishFile(2), {once: true});
    picker.addEventListener('change', async event => {
      const file = event.target.files[0];
      if (!file) { finishFile(2); return; }
      try {
        if (file.size > 8 * 1024 * 1024) throw new Error('Uploads must be at most 8 MiB.');
        const bytes = new Uint8Array(await file.arrayBuffer());
        const name = file.name.replace(/[^a-zA-Z0-9._-]/g, '_');
        const directory = '/projects/' + (++uploadId);
        FS.mkdirTree(directory);
        const target = directory + '/' + (name || 'project.lisp');
        FS.writeFile(target, bytes);
        finishFile(1, target);
      } catch (error) { finishFile(3, String(error.message || error)); }
    }, {once: true});
    document.body.appendChild(picker);
    picker.click();
  }
  api.operation = (code, value, text) => {
    try {
      switch (code) {
        case 4: chooseFile(value !== 0, text); return 0;
        case 5: return fileStatus;
        case 6: {
          const bytes = FS.readFile(text);
          const url = URL.createObjectURL(new Blob([bytes], {
            type: text.endsWith('.wav') ? 'audio/wav' :
                  text.endsWith('.svg') ? 'image/svg+xml' : 'text/plain;charset=utf-8'
          }));
          const link = document.createElement('a');
          link.href = url; link.download = text.split('/').pop();
          document.body.appendChild(link); link.click(); link.remove();
          setTimeout(() => URL.revokeObjectURL(url), 30000);
          return 0;
        }
        default: throw new Error('Unknown browser file operation');
      }
    } catch (error) { return fail(error); }
  };
  api.rename = (source, target) => {
    try { FS.rename(source, target); return 0; }
    catch (error) { return fail(error); }
  };
  return api;
})();
