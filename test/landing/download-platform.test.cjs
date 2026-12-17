const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const dir = path.join(__dirname, '../../landing');
const window = {};
vm.runInNewContext(fs.readFileSync(path.join(dir, 'js/download-platform.js'), 'utf8'), {window});
const { detect, recommend } = window.NeoRecallDownloadPlatform;
const config = JSON.parse(fs.readFileSync(path.join(dir, 'downloads.html'), 'utf8')
  .match(/<script id="downloads-config" type="application\/json">([\s\S]+?)<\/script>/)[1]);
function classify(name) {
  const rule = config.rules.find(r => new RegExp(r.pattern).test(name));
  return { ...rule, asset: {name} };
}
test('real Windows release ZIP is a primary app; ARM or unknown never get an x64 recommendation', () => {
  const zip = classify('NeoRecall-Windows-x64-0.1.4.zip');
  assert.equal(zip.section, 'app');
  assert.equal(recommend([zip], detect({userAgent: 'Windows NT 10.0; Win64; x64'})), zip);
  for (const hints of [{architecture: 'arm', bitness:'64'}, {architecture:'x86', bitness:'32'}, {}])
    assert.equal(recommend([zip], detect({platform: 'Win32'}, hints)), null);
});
test('unknown Mac gets a universal app but not a guessed CLI; iPad is not a Mac', () => {
  const mac = detect({platform:'MacIntel', userAgent:'Intel Mac OS X'});
  const cli = classify('neorecall-cli-macos-arm64');
  const app = classify('NeoRecall-macOS-0.1.4.dmg');
  assert.equal(recommend([cli], mac), null);
  assert.equal(recommend([app], mac), app);
  assert.equal(recommend([app], detect({platform:'MacIntel', maxTouchPoints:5})), null);
});
test('Linux distro preference cannot override architecture; Android is not Linux', () => {
  const client = detect({userAgent:'Mozilla Linux aarch64 Ubuntu'});
  const x64 = { platform:'linux', arch:'x64', asset:{name:'tool.deb'} };
  const arm = classify('neorecall-cli-linux-arm64');
  assert.equal(recommend([x64, arm], client), arm);
  assert.equal(recommend([x64], client), null);
  assert.equal(detect({userAgent:'Android Linux aarch64'}).os, 'android');
});
