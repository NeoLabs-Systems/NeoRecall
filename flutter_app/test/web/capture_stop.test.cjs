'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const source = readFileSync(join(__dirname, '../../web/audio_capture_worklet.js'), 'utf8');

function fixture() {
  const released = [];
  const track = (name) => ({
    stop() { released.push(name); },
    addEventListener() {},
  });
  const mic = track('mic'), audio = track('display audio'), video = track('display video');
  const connected = { connect() { return this; } };
  let open;
  const requested = new Promise((resolve) => { open = resolve; });
  const realm = {
    window: {},
    navigator: {
      storage: { persist: async () => true },
      mediaDevices: {
        getUserMedia: async () => ({ getTracks: () => [mic] }),
        getDisplayMedia: async () => ({ getTracks: () => [audio, video], getAudioTracks: () => [audio] }),
      },
    },
    AudioContext: class {
      sampleRate = 16000;
      audioWorklet = { addModule: async () => {} };
      createMediaStreamSource() { return connected; }
      createGain() { return { ...connected, gain: {} }; }
      async resume() {}
      async close() { released.push('context'); }
    },
    AudioWorkletNode: class {
      port = {};
      connect() { return connected; }
      disconnect() { released.push('node'); }
    },
    MediaStream: class {},
    setInterval: () => 1,
    clearInterval() {},
    indexedDB: { open() { const request = {}; open(request); return request; } },
  };
  vm.runInNewContext(source, realm);
  return { api: realm.window.NeoRecallCapture, released, requested };
}

for (const fails of [false, true]) {
  test(`stop releases sources before recovery storage ${fails ? 'rejects' : 'completes'}`, async () => {
    const { api, released, requested } = fixture();
    await new Promise((resolve, reject) => api.start(true, true, 1000, 0, resolve, reject));
    const stopped = new Promise((resolve, reject) => api.stop(resolve, reject));
    const request = await requested;
    assert.deepEqual(released, ['node', 'mic', 'display audio', 'display video']);
    if (fails) {
      request.error = new Error('storage unavailable');
      request.onerror();
      await assert.rejects(stopped, (message) => String(message).includes('storage unavailable'));
    } else {
      const transaction = { objectStore: () => ({ delete() {} }) };
      request.result = { transaction: () => transaction, close() {} };
      request.onsuccess();
      await new Promise((resolve) => setImmediate(resolve));
      transaction.oncomplete();
      await stopped;
    }
    assert.deepEqual(released, ['node', 'mic', 'display audio', 'display video', 'context']);
  });
}
