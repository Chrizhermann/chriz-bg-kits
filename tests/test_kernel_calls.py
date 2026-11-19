"""Exercise the native argument emitters used when component 100 starts."""

import pytest

from .test_chriz_bg_kits import _load_mod_lua, _new_lua_env


@pytest.mark.parametrize('module', ['M_CBKCMB.lua', 'M_CBKWPN.lua'])
def test_kernel_call_arguments_have_instruction_boundaries(module):
    lua, startup, _ = _new_lua_env({'CBKWPN': []})
    argument_blocks = []

    def capture_arguments(name, options):
        for index, emit in options['args'].items():
            fragments = emit(8 * index)
            if isinstance(fragments, tuple):
                fragments = fragments[0]
            # EEex concatenates string fragments directly. Interpolation arguments
            # carry numbers and cannot supply a missing newline between instructions.
            parts = [fragments[i] for i in range(1, len(fragments) + 1)]
            source = ''.join(part for part in parts if isinstance(part, str))
            argument_blocks.append((name, source.replace('#ENDL', '\n')))
        return lua.table()

    lua.globals().EEex_GenLuaCall = capture_arguments
    lua.execute(_load_mod_lua(module))
    for start in startup:
        start()
    assert argument_blocks, f'{module} did not generate its native calls'
    for name, block in argument_blocks:
        for line in block.splitlines():
            assert line.count('mov ') <= 1, f'{name} joined two instructions: {line}'
