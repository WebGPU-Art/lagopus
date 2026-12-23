import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';
import test from 'node:test';
import { to_tag, _$L_, _$n__$M_ } from '../js-out/calcit.core.mjs';

// Observe the generated buffers before they reach the WebGPU renderer.
const renderer = `
  export const create_renderer = options => { globalThis.__lagopusRendererCalls = (globalThis.__lagopusRendererCalls ?? 0) + 1; return options; };
  export const u32buffer = values => Uint32Array.from(values);
  export const new_buffer_format_length = (format, length) =>
    globalThis.__lagopusInvalidFactory === 'length' ? {} : new Float32Array(length * (format.endsWith('x3') ? 3 : 1));
  export const new_buffer_format_array = (_format, values) =>
    globalThis.__lagopusInvalidFactory === 'array' ? null : Float32Array.from(values);
`;
const hook = registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier === './lagopus.core.gpu.mjs') {
      return { url: 'data:text/javascript,' + encodeURIComponent(renderer), shortCircuit: true };
    }
    return nextResolve(specifier, context);
  },
});
const { object: make_object, object_writer_with } = await import('../js-out/lagopus.alias.mjs');
hook.deregister();

// Exercise the streaming writer path and buffer factory validation.
test('streamed vertex attributes reach the renderer in order', () => {
  const attr = _$n__$M_(to_tag('field'), to_tag('position'), to_tag('format'), 'float32x3');
  const options = _$n__$M_(to_tag('shader'), '', to_tag('topology'), to_tag('triangle-list'), to_tag('attrs-list'), _$L_(attr), to_tag('indices'), _$L_(0, _$L_(1, 2)));
  const result = object_writer_with(options, emit => emit(_$L_(_$L_(1, 2, 3), _$L_(4, 5, 6))), value => value);
  assert.equal(result.verticesLength, 2);
  assert.deepEqual(Array.from(result.vertices[0]), [1, 2, 3, 4, 5, 6]);
  assert.ok(result.indices instanceof Uint32Array);
  assert.deepEqual(Array.from(result.indices), [0, 1, 2]);
});

test('rejects invalid buffer factory results before creating a renderer', () => {
  const before = globalThis.__lagopusRendererCalls;
  const attr = _$n__$M_(to_tag('field'), to_tag('position'), to_tag('format'), 'float32x3');
  const options = _$n__$M_(to_tag('shader'), '', to_tag('topology'), to_tag('triangle-list'), to_tag('attrs-list'), _$L_(attr));
  try {
    globalThis.__lagopusInvalidFactory = 'length';
    const directOptions = _$n__$M_(to_tag('shader'), '', to_tag('topology'), to_tag('triangle-list'), to_tag('attrs-list'), _$L_(attr), to_tag('data'), _$L_(_$n__$M_(to_tag('position'), _$L_(1, 2, 3))));
    assert.throws(() => make_object(directOptions), /NumberBuffer/);
    globalThis.__lagopusInvalidFactory = 'array';
    assert.throws(() => object_writer_with(options, emit => emit(_$L_(_$L_(1, 2, 3))), value => value), /NumberBuffer/);
    assert.equal(globalThis.__lagopusRendererCalls, before);
  } finally {
    delete globalThis.__lagopusInvalidFactory;
  }
});
