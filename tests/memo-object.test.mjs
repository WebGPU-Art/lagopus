import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';
import test from 'node:test';

// The cache accepts plain JS objects without invoking the browser renderer.
const hook = registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier === './lagopus.core.gpu.mjs') {
      return {
        url: 'data:text/javascript,export%20const%20create_renderer%3Dundefined%2Cu32buffer%3Dundefined%2Cnew_buffer_format_length%3Dundefined%2Cnew_buffer_format_array%3Dundefined%3B',
        shortCircuit: true,
      };
    }
    return nextResolve(specifier, context);
  },
});
const { memo_object } = await import('../js-out/lagopus.alias.mjs');
hook.deregister();

test('memo-object reuses the same JS object for the same callback', () => {
  let calls = 0;
  const make = () => ({ frame: ++calls });

  assert.strictEqual(memo_object(make), memo_object(make));
  assert.equal(calls, 1);
});

test('memo-object rejects non-object values and caches the failure', () => {
  let calls = 0;
  const make = () => {
    calls += 1;
    return 42;
  };

  assert.throws(() => memo_object(make), /Expected a cached renderer host object/);
  assert.throws(() => memo_object(make), /Expected a cached renderer host object/);
  assert.equal(calls, 1);
});
