// SHELL_QML points to the root of a patched Caelestia checkout.
const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');

const dir = join(process.env.SHELL_QML || '/etc/xdg/quickshell/caelestia', 'modules/overlays');

function handler(file, signature, args, context) {
    const source = readFileSync(join(dir, file + '.qml'), 'utf8');
    const start = source.indexOf(signature);
    assert.notEqual(start, -1, signature);
    const indent = source.slice(source.lastIndexOf('\n', start) + 1, start);
    const end = source.indexOf('\n' + indent + '}', start);
    assert.notEqual(end, -1, signature);
    return vm.runInContext('(' + args + ') => ' + source.slice(source.indexOf('{', start), end) + '\n}', context);
}

function picker() {
    const saves = [];
    const cState = { open: true, exporting: false };
    const selection = {
        empty: true, selecting: false, selectClients: true,
        start: { x: 0, y: 0 }, end: { x: 0, y: 0 },
        get rect() {
            const { start, end } = this;
            return { x: Math.min(start.x, end.x), y: Math.min(start.y, end.y),
                width: Math.abs(start.x - end.x), height: Math.abs(start.y - end.y) };
        },
        clear() { this.empty = true; this.selecting = false; },
    };
    const context = vm.createContext({
        cState, selection, scope: { cState }, root: { retryOnFailure: true },
        Qt: { LeftButton: 1, RightButton: 2, BlankCursor: 0, CrossCursor: 1,
            styleHints: { startDragDistance: 10 } },
        Toaster: { toast() {} }, Toast: { Error: 3 },
        capture: { ready: false, session: {
            save: rect => saves.push(rect), copy: rect => saves.push(rect),
        } },
        resizeMode: false, movingRegion: false, selectCancelled: false, pendingSelect: false,
        clients: { rectAt: () => null }, hoveredRect: { x: 0, y: 0, width: 900, height: 600 },
        toGlobal: (x, y) => ({ x: x + 1920, y }),
    });
    context.exportRegion = handler('CaptureSurface', 'function exportRegion(', 'region, copy', context);
    context.selected = region => context.exportRegion(region, false);
    const event = name => {
        const run = handler('RegionSelect', name + ': event =>', 'event', context);
        return (x, y, button = 1) => run({ x, y, button });
    };
    return { saves, context, cState, press: event('onPressed'), move: event('onPositionChanged'),
        release: event('onReleased'), fail: handler('CaptureOverlay', 'function exportFailed(', '', context),
        cursor: handler('CaptureSurface', 'cursorShape:', '', context) };
}

for (const delta of [0, 0.25, 4]) {
    test('window click with ' + delta + ' px jitter respects the monitor offset', () => {
        const p = picker();
        p.press(10, 20);
        p.move(10 + delta, 20 + delta);
        p.release(10 + delta, 20 + delta);
        assert.deepEqual(p.saves, [{ x: 1920, y: 0, width: 900, height: 600 }]);
    });
}

test('drag stays a drag after returning near the origin and hover cannot change the crop', () => {
    const p = picker();
    p.press(100, 100);
    p.move(90, 100);
    p.move(98, 97);
    p.release(98, 97);
    p.move(20, 20);
    assert.deepEqual(p.saves, [{ x: 2018, y: 97, width: 2, height: 3 }]);
});

test('one export across all surfaces, failure permits retry, closing prevents late saves', () => {
    const p = picker();
    p.press(1, 1);
    p.release(1, 1);
    p.context.exportRegion({}, true);
    assert.equal(p.saves.length, 1);
    p.fail();
    p.context.exportRegion({}, true);
    assert.equal(p.saves.length, 2);
    p.fail();
    p.cState.open = false;
    p.context.exportRegion({}, false);
    assert.equal(p.saves.length, 2);
});

test('empty drag and right click do not export', () => {
    const p = picker();
    p.press(1, 1);
    p.move(20, 1);
    p.release(20, 1);
    p.press(20, 10, 2);
    p.release(20, 10, 2);
    assert.equal(p.saves.length, 0);
});

test('cursor remains hidden until the frozen frame arrives', () => {
    const p = picker();
    assert.equal(p.cursor(), 0);
    p.context.capture.ready = true;
    p.context.root.cState = p.cState;
    assert.equal(p.cursor(), 1);
});
