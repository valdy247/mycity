extends RefCounted
# Technical traces are opt-in, independent of click reports and game controls.
static var verbose := OS.get_cmdline_user_args().has("--runtime-diagnostics")
static func diagnostics() -> bool: return verbose
