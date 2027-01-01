#!/usr/bin/env python3
"""Test target-scoped hiding of the unsupported Redox ARM32 ucontext ABI."""
from __future__ import annotations
import importlib.util, json, os, tempfile
from pathlib import Path

PATCH = Path(__file__).resolve().parents[1] / "recipes/dev/rust/patch-libc-redox-armv7.py"
SPEC = importlib.util.spec_from_file_location("armv7_libc_patch", PATCH)
if SPEC is None or SPEC.loader is None:
    raise SystemExit("could not import ARMv7 libc patch helper")
MOD = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MOD)

# Mirror the upstream shape: mcontext_t exists only on the architectures
# that already publish its definition; ARM32 must not receive a guessed ABI.
FIXTURE = """#[cfg(any(target_arch = "x86", target_arch = "x86_64", target_arch = "aarch64", target_arch = "riscv64"))]
pub type mcontext_t = mcontext;
pub type ucontext_t = ucontext;
s! {
    pub struct ucontext {
        pub uc_link: *mut ucontext_t,
        pub uc_mcontext: mcontext_t,
    }
}
#[cfg(target_arch = "x86")]
pub struct mcontext { _opaque: [c_uchar; 512] }
"""


def check_recipe() -> None:
    source = (PATCH.parent / "recipe.toml").read_text(encoding="utf-8")
    guard = 'if [ "${COOKBOOK_CROSS_TARGET:-}" = "armv7-unknown-redox" ]; then'
    start = source.index(guard)
    end = source.index('\nfi\n\nif [ "${COOKBOOK_HOST_SYSROOT}"', start)
    if "export BOOTSTRAP_SKIP_TARGET_SANITY=1" not in source[start:end]:
        raise SystemExit("Rust stage0 sanity bypass is not scoped to ARMv7")
    call = 'python3 "${COOKBOOK_RECIPE}/patch-libc-redox-armv7.py"'
    install = 'python3 "${COOKBOOK_SOURCE}/x.py" install'
    if call not in source or source.index(call) >= source.index(install):
        raise SystemExit("libc ucontext patch must run before Rust stage1-std")

    # The cross recipe builds multiple target standard libraries in one install
    # tree; host GNU strip cannot process the ARMv7 and wasm artifacts.
    rust_script = source.split('script = """', 1)[1].split('"""', 1)[0]
    no_strip = "export COOKBOOK_NOSTRIP=1"
    if no_strip not in rust_script or rust_script.index(no_strip) >= rust_script.index(install):
        raise SystemExit("mixed-target Rust install must disable the host-only Cookbook strip pass")
    cross_config = (PATCH.parent / "config-cross.toml").read_text(encoding="utf-8")
    if 'target = ["TARGET", "COOKBOOK_TARGET", "wasm32-wasip1"]' not in cross_config:
        raise SystemExit("Rust cross config no longer matches the mixed-target install contract")
    print("ARMV7_REDOX_MIXED_TARGET_INSTALL_NOSTRIP_PASS")
    print("ARMV7_REDOX_LIBC_RECIPE_INTEGRATION_PASS")


def check_patch() -> None:
    with tempfile.TemporaryDirectory(prefix="armv7-libc-ucontext-") as tmp:
        path = Path(tmp) / "mod.rs"
        path.write_text(FIXTURE, encoding="utf-8")
        if not MOD.patch_module(path):
            raise SystemExit("first patch application did not change fixture")
        patched = path.read_text(encoding="utf-8")
        expected = ("// Redox ARMv7 has no published POSIX ucontext/mcontext ABI. The kernel's\n"
                    "// InterruptStack is an internal exception frame, not a ucontext_t layout.\n"
                    '#[cfg(not(target_arch = "arm"))]\n')
        if patched.count(expected) != 2:
            raise SystemExit("both ucontext declarations must be ARM-gated")
        if "pub type mcontext_t = mcontext;" not in patched:
            raise SystemExit("existing non-ARM mcontext alias was unexpectedly changed")
        if '#[cfg(any(target_arch = "x86", target_arch = "x86_64", target_arch = "aarch64", target_arch = "riscv64"))]' not in patched:
            raise SystemExit("existing architecture gate for mcontext_t was changed")
        if MOD.patch_module(path):
            raise SystemExit("patch is not idempotent")
        if path.read_text(encoding="utf-8") != patched:
            raise SystemExit("second patch changed the fixture")
    print("ARMV7_REDOX_LIBC_UCONTEXT_PATCH_PASS")


def check_metadata_lookup() -> None:
    with tempfile.TemporaryDirectory(prefix="armv7-libc-metadata-") as tmp:
        root = Path(tmp)
        manifest = root / "library/sysroot/Cargo.toml"
        manifest.parent.mkdir(parents=True)
        manifest.write_text("[package]\nname='fixture'\nversion='0.1.0'\n", encoding="utf-8")
        crate = root / ".cargo/registry/src/cache/libc-0.2.192"
        module = crate / "src/unix/redox/mod.rs"
        module.parent.mkdir(parents=True)
        module.write_text(FIXTURE, encoding="utf-8")
        cargo, args_log = root / "fake-cargo", root / "args.json"
        cargo.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, sys\n"
            "json.dump(sys.argv[1:], open(os.environ['ARGS_LOG'], 'w'))\n"
            "p={'name':'libc','version':'0.2.192','source':'registry+https://index',"
            "'manifest_path':os.environ['LIBC_MANIFEST']}\n"
            "decoy={'name':'libc','version':'0.2.191','source':'registry+https://index',"
            "'manifest_path':os.environ['DECOY_MANIFEST']}\n"
            "print(json.dumps({'packages':[p,decoy], 'workspace_members':[], 'resolve':None}))\n",
            encoding="utf-8")
        cargo.chmod(0o755)
        old_env = {key: os.environ.get(key) for key in (
            "CARGO", "ARGS_LOG", "LIBC_MANIFEST", "DECOY_MANIFEST",
            "ARMV7_RUST_CARGO_TOOLCHAIN",
        )}
        try:
            os.environ["CARGO"] = str(cargo)
            os.environ["ARGS_LOG"] = str(args_log)
            os.environ["LIBC_MANIFEST"] = str(crate / "Cargo.toml")
            os.environ["DECOY_MANIFEST"] = str(root / "decoy" / "Cargo.toml")
            if MOD.locate_libc(root) != module:
                raise SystemExit("Cargo metadata returned the wrong libc path")
        finally:
            for key, value in old_env.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value
        args = json.loads(args_log.read_text(encoding="utf-8"))
        for option in ("+nightly-2026-05-24", "metadata", "--format-version", "1", "--locked", "--manifest-path"):
            if option not in args:
                raise SystemExit(f"Cargo metadata invocation omitted {option}")
        if args.index("+nightly-2026-05-24") > args.index("metadata"):
            raise SystemExit("pinned nightly selector must precede the Cargo metadata subcommand")
        if "--filter-platform" in args or "armv7-unknown-redox" in args:
            raise SystemExit("metadata lookup must not ask Stage 0 to resolve the custom ARMv7 target")
        if "--no-deps" in args:
            raise SystemExit("metadata lookup must include dependency packages for all targets")
    print("ARMV7_REDOX_LIBC_METADATA_LOOKUP_PASS")


if __name__ == "__main__":
    check_recipe()
    check_patch()
    check_metadata_lookup()
