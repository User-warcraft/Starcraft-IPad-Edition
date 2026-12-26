const fs = require('fs');
const html = fs.readFileSync('Documentation/PHASE7_VISUAL_PREVIEW.html','utf8');
const payload = html.match(/<script id="frames-data" type="application\/json">(.*?)<\/script>/s)[1].replace(/<\\\//g,'</');
const js = html.match(/<script>(.*?)<\/script>/s)[1];
const noop = () => {};
const ctx = new Proxy({}, { get: (t,k) => (k in t ? t[k] : noop), set: (t,k,v) => (t[k]=v, true) });
const els = { 'frames-data': { textContent: payload } };
function el(id) {
  if (!els[id]) els[id] = {
    textContent: '', innerHTML: '', checked: id==='toggle-fog', value: '100',
    width: id==='map'?960:190, height: id==='map'?720:152,
    getContext: () => ctx, appendChild: noop, classList: {toggle:noop},
    addEventListener: noop, onclick: null, onchange: null, oninput: null
  };
  return els[id];
}
global.document = {
  getElementById: el,
  createElement: () => el('_tmp'),
  querySelectorAll: () => [],
  addEventListener: noop
};
global.window = { addEventListener: noop };
global.setInterval = () => 1;
global.clearInterval = noop;
eval(js);
console.log('SMOKE OK: frame0 label=', el('frame-label').textContent, 'res=', el('resources').innerHTML.length, 'cmds=', el('commands').innerHTML.length);
