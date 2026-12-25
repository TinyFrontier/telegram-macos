p = 'packages/Loom/Devkit/desktop/Package.swift'
s = open(p, encoding='utf-8').read()
for a, b in (('let services = Context.environment["LOOM_PLATFORM_SERVICES"] ?? Context.packageDirectory + "/../../../PlatformServices"',
              'let services = URL(fileURLWithPath: Context.environment["LOOM_PLATFORM_SERVICES"] ?? Context.packageDirectory + "/../../../PlatformServices").standardized.path'),
             ('path: services + "/../PlatformIsolation")', 'path: URL(fileURLWithPath: services + "/../PlatformIsolation").standardized.path)')):
    assert s.count(a) == 1, a
    s = s.replace(a, b)
open(p, 'w', encoding='utf-8', newline='\n').write(s)
S = 'third-party/widget-sandbox/packages/ios/Sources/WidgetSandbox/'
SEARCH = '''
func memmem(_ bytes: UnsafeRawPointer, _ count: Int, _ needle: UnsafeRawPointer, _ length: Int) -> UnsafeMutableRawPointer? {
    guard length > 0, count >= length else { return nil }
    for start in 0...(count - length) where memcmp(bytes + start, needle, length) == 0 {
        return UnsafeMutableRawPointer(mutating: bytes + start)
    }
    return nil
}
'''
for name, a, b in (('QuickJSContext', '''        var t = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t)
        return TimeInterval(t.tv_sec) + TimeInterval(t.tv_nsec) / 1e9
''', '        MainTimeMeter.threadCPUTime()\n'),
                   ('WidgetShellPool', 'usleep(500)', 'Thread.sleep(forTimeInterval: 0.0005)'),
                   ('IconExpansion', None, SEARCH)):
    s = open(S + name + '.swift', encoding='utf-8').read()
    if a is None:
        s += b
    else:
        assert s.count(a) == 1, name
        s = s.replace(a, b)
    open(S + name + '.swift', 'w', encoding='utf-8', newline='\n').write(s)
print('FACT patched')
