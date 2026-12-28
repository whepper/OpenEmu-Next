#!/usr/bin/env python3
"""Generate the OpenEmu Next core manifest, per-core appcasts and core zips.

The release workflow builds the ``OpenEmu + Cores`` scheme and feeds the
resulting ``DerivedData/Build/Products/Release`` directory into this script.
Everything generated here is published to the rolling GitHub ``cores`` release:

  * ``oecores.xml``                  - core manifest read by ``CoreUpdater``
  * ``<slug>_appcast.xml``           - per-core Sparkle-style update appcast
  * ``<slug>_<version>.zip``         - arm64 core plugin archive

Only Python 3 standard library plus macOS ``ditto``, ``codesign`` and ``lipo``
are required. Source plugin bundles and vendored source files are never modified: a
staged copy is created to patch ``SUFeedURL`` and re-sign ad-hoc before zipping.
"""

from __future__ import annotations

import argparse
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from dataclasses import dataclass
from pathlib import Path

SPARKLE_NAMESPACE = "http://www.andymatuschak.org/xml-namespaces/sparkle"
DEFAULT_MINIMUM_SYSTEM_VERSION = "27.0"
DEFAULT_REPOSITORY = "whepper/OpenEmu-Next"
DEFAULT_TAG = "cores"

MACHO_MAGICS = {
    b"\xfe\xed\xfa\xce",  # MH_MAGIC
    b"\xce\xfa\xed\xfe",  # MH_CIGAM
    b"\xfe\xed\xfa\xcf",  # MH_MAGIC_64
    b"\xcf\xfa\xed\xfe",  # MH_CIGAM_64
    b"\xca\xfe\xba\xbe",  # FAT_MAGIC
    b"\xbe\xba\xfe\xca",  # FAT_CIGAM
    b"\xca\xfe\xba\xbf",  # FAT_MAGIC_64
    b"\xbf\xba\xfe\xca",  # FAT_CIGAM_64
}

ET.register_namespace("sparkle", SPARKLE_NAMESPACE)


class FeedError(Exception):
    pass


@dataclass
class Core:
    source_path: Path
    identifier: str
    name: str
    version: str
    short_version: str | None
    minimum_system_version: str
    systems: list[tuple[str, str]]
    slug: str
    appcast_filename: str
    zip_filename: str
    appcast_url: str
    zip_url: str
    zip_size: int = 0


def run_tool(args: list[str], description: str) -> str:
    try:
        result = subprocess.run(args, capture_output=True, text=True, check=False)
    except OSError as exc:
        raise FeedError(f"Failed to run {description} ({' '.join(args)}): {exc}") from exc
    if result.returncode != 0:
        detail = (result.stderr or result.stdout).strip()
        raise FeedError(f"{description} failed ({' '.join(args)}): {detail}")
    return result.stdout.strip()


def load_plist(path: Path, description: str) -> dict:
    try:
        with path.open("rb") as handle:
            value = plistlib.load(handle)
    except (OSError, plistlib.InvalidFileException) as exc:
        raise FeedError(f"Failed to read {description} at {path}: {exc}") from exc
    if not isinstance(value, dict):
        raise FeedError(f"{description} at {path} is not a dictionary plist")
    return value


def sanitize_slug(text: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "", text.lower())
    if not slug:
        raise FeedError(f"Could not derive a safe filename slug from {text!r}")
    return slug


def sanitize_asset_component(text: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "_", text).strip("._-")
    if not cleaned:
        raise FeedError(f"Could not derive a safe asset component from {text!r}")
    return cleaned


def is_macho(path: Path) -> bool:
    try:
        with path.open("rb") as handle:
            return handle.read(4) in MACHO_MAGICS
    except OSError:
        return False


def validate_arm64_only(plugin: Path) -> int:
    macho_files = 0
    for file in sorted(plugin.rglob("*")):
        if file.is_symlink() or not file.is_file():
            continue
        if not is_macho(file):
            continue
        archs = set(run_tool(["lipo", "-archs", str(file)], "lipo").split())
        if archs != {"arm64"}:
            relative = file.relative_to(plugin)
            raise FeedError(
                f"{plugin.name}: {relative} must be arm64-only, found {sorted(archs) or ['none']}"
            )
        macho_files += 1

    if macho_files == 0:
        raise FeedError(f"{plugin.name}: no Mach-O binaries found")
    return macho_files


def collect_system_names(products_dir: Path) -> dict[str, str]:
    names: dict[str, str] = {}
    for plugin in sorted(products_dir.glob("*.oesystemplugin")):
        info_path = plugin / "Contents" / "Info.plist"
        if not info_path.is_file():
            continue
        info = load_plist(info_path, "system plugin Info.plist")
        identifier = info.get("OESystemIdentifier")
        if not isinstance(identifier, str) or not identifier:
            continue
        name = info.get("OESystemName")
        names[identifier] = name if isinstance(name, str) and name else identifier
    return names


def collect_cores(
    products_dir: Path,
    output_dir: Path,
    release_base_url: str,
    system_names: dict[str, str],
) -> list[Core]:
    plugins = sorted(products_dir.glob("*.oecoreplugin"))
    if not plugins:
        raise FeedError(f"No .oecoreplugin bundles found in {products_dir}")

    cores: list[Core] = []
    seen_slugs: dict[str, str] = {}
    seen_identifiers: dict[str, str] = {}

    for plugin in plugins:
        info_path = plugin / "Contents" / "Info.plist"
        if not info_path.is_file():
            raise FeedError(f"{plugin.name}: missing Contents/Info.plist")

        info = load_plist(info_path, f"core plugin Info.plist for {plugin.name}")

        bundle_identifier = info.get("CFBundleIdentifier")
        if not isinstance(bundle_identifier, str) or not bundle_identifier.strip():
            raise FeedError(f"{plugin.name}: missing CFBundleIdentifier")
        identifier = bundle_identifier.strip().lower()
        if identifier in seen_identifiers:
            raise FeedError(
                f"{plugin.name}: duplicate bundle identifier {identifier} "
                f"(already used by {seen_identifiers[identifier]})"
            )

        version = info.get("CFBundleVersion")
        if not isinstance(version, str) or not version.strip():
            raise FeedError(f"{plugin.name}: missing CFBundleVersion")
        version = version.strip()

        executable = info.get("CFBundleExecutable")
        if not isinstance(executable, str) or not executable.strip():
            raise FeedError(f"{plugin.name}: missing CFBundleExecutable")
        executable_path = plugin / "Contents" / "MacOS" / executable
        if not executable_path.is_file():
            raise FeedError(f"{plugin.name}: missing executable at {executable_path}")

        validate_arm64_only(plugin)

        name = info.get("CFBundleName")
        if not isinstance(name, str) or not name.strip():
            name = executable
        name = name.strip()

        short_version = info.get("CFBundleShortVersionString")
        if not isinstance(short_version, str) or not short_version.strip():
            short_version = None
        else:
            short_version = short_version.strip()

        minimum_system_version = info.get("LSMinimumSystemVersion")
        if not isinstance(minimum_system_version, str) or not minimum_system_version.strip():
            minimum_system_version = DEFAULT_MINIMUM_SYSTEM_VERSION
        else:
            minimum_system_version = minimum_system_version.strip()

        raw_systems = info.get("OESystemIdentifiers")
        if not isinstance(raw_systems, list) or not raw_systems:
            raise FeedError(f"{plugin.name}: missing OESystemIdentifiers")
        systems: list[tuple[str, str]] = []
        for system_identifier in raw_systems:
            if not isinstance(system_identifier, str) or not system_identifier:
                raise FeedError(f"{plugin.name}: invalid OESystemIdentifiers entry")
            systems.append((system_identifier, system_names.get(system_identifier, system_identifier)))

        slug = sanitize_slug(plugin.stem)
        if slug in seen_slugs:
            raise FeedError(
                f"Core appcast/zip slug collision for {slug!r}: "
                f"{seen_slugs[slug]} and {plugin.name}"
            )
        seen_slugs[slug] = plugin.name
        seen_identifiers[identifier] = plugin.name

        version_component = sanitize_asset_component(version)
        appcast_filename = f"{slug}_appcast.xml"
        zip_filename = f"{slug}_{version_component}.zip"

        cores.append(
            Core(
                source_path=plugin,
                identifier=identifier,
                name=name,
                version=version,
                short_version=short_version,
                minimum_system_version=minimum_system_version,
                systems=systems,
                slug=slug,
                appcast_filename=appcast_filename,
                zip_filename=zip_filename,
                appcast_url=f"{release_base_url}/{appcast_filename}",
                zip_url=f"{release_base_url}/{zip_filename}",
            )
        )

    return cores


def package_cores(cores: list[Core], output_dir: Path, staging_root: Path) -> None:
    for core in cores:
        staged_plugin = staging_root / core.source_path.name
        shutil.copytree(core.source_path, staged_plugin, symlinks=True)

        info_path = staged_plugin / "Contents" / "Info.plist"
        info = load_plist(info_path, f"staged Info.plist for {core.name}")
        info["SUFeedURL"] = core.appcast_url
        with info_path.open("wb") as handle:
            plistlib.dump(info, handle, fmt=plistlib.FMT_XML, sort_keys=True)

        # Patching Info.plist invalidates the build's ad-hoc signature; re-sign
        # the staged copy only so the source bundle stays untouched.
        run_tool(
            ["codesign", "--force", "--sign", "-", "--timestamp=none", str(staged_plugin)],
            f"codesign of staged {core.name}",
        )
        run_tool(
            ["codesign", "--verify", "--deep", "--strict", str(staged_plugin)],
            f"codesign verification of staged {core.name}",
        )

        zip_path = output_dir / core.zip_filename
        if zip_path.exists():
            zip_path.unlink()
        run_tool(
            [
                "ditto",
                "-c",
                "-k",
                "--sequesterRsrc",
                "--keepParent",
                str(staged_plugin),
                str(zip_path),
            ],
            f"ditto archive of {core.name}",
        )
        if not zip_path.is_file():
            raise FeedError(f"Failed to create {zip_path}")
        core.zip_size = zip_path.stat().st_size


def write_appcast(core: Core, output_dir: Path, repository_url: str) -> None:
    rss = ET.Element("rss", {"version": "2.0"})
    channel = ET.SubElement(rss, "channel")

    title = ET.SubElement(channel, "title")
    title.text = f"OpenEmu Next {core.name} Core Updates"

    link = ET.SubElement(channel, "link")
    link.text = repository_url

    description = ET.SubElement(channel, "description")
    description.text = f"Core update feed for {core.name} (OpenEmu Next)."

    item = ET.SubElement(channel, "item")
    item_title = ET.SubElement(item, "title")
    item_title.text = f"{core.name} {core.short_version or core.version}"

    enclosure_attributes = {
        "url": core.zip_url,
        "length": str(core.zip_size),
        "type": "application/octet-stream",
        f"{{{SPARKLE_NAMESPACE}}}version": core.version,
    }
    if core.short_version:
        enclosure_attributes[f"{{{SPARKLE_NAMESPACE}}}shortVersionString"] = core.short_version
    ET.SubElement(item, "enclosure", enclosure_attributes)

    minimum_system_version = ET.SubElement(
        item, f"{{{SPARKLE_NAMESPACE}}}minimumSystemVersion"
    )
    minimum_system_version.text = core.minimum_system_version

    ET.indent(rss, space="  ")
    path = output_dir / core.appcast_filename
    ET.ElementTree(rss).write(path, encoding="utf-8", xml_declaration=True)


def write_manifest(cores: list[Core], output_dir: Path) -> None:
    root = ET.Element("cores")
    for core in sorted(cores, key=lambda value: value.identifier):
        core_element = ET.SubElement(
            root,
            "core",
            {
                "id": core.identifier,
                "name": core.name,
                "appcastURL": core.appcast_url,
            },
        )
        systems_element = ET.SubElement(core_element, "systems")
        for system_identifier, system_name in core.systems:
            system_element = ET.SubElement(systems_element, "system", {"id": system_identifier})
            system_element.text = system_name

    ET.indent(root, space="  ")
    path = output_dir / "oecores.xml"
    ET.ElementTree(root).write(path, encoding="utf-8", xml_declaration=True)


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Generate OpenEmu Next core manifest, appcasts and core zips."
    )
    parser.add_argument(
        "--products-dir",
        required=True,
        type=Path,
        help="Directory containing built *.oecoreplugin and *.oesystemplugin bundles.",
    )
    parser.add_argument(
        "--output-dir",
        required=True,
        type=Path,
        help="Directory to write oecores.xml, appcasts and core zips into.",
    )
    parser.add_argument(
        "--repository",
        default=DEFAULT_REPOSITORY,
        help=f"GitHub repository (owner/name) for asset URLs (default: {DEFAULT_REPOSITORY}).",
    )
    parser.add_argument(
        "--tag",
        default=DEFAULT_TAG,
        help=f"GitHub release tag hosting the core feed (default: {DEFAULT_TAG}).",
    )
    parser.add_argument(
        "--expected-cores",
        type=int,
        default=None,
        help="Optional exact number of core plugins expected; fail otherwise.",
    )
    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    args = parse_args(argv)

    if not re.fullmatch(r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+", args.repository):
        raise FeedError(f"Invalid --repository value: {args.repository!r}")
    if not re.fullmatch(r"[A-Za-z0-9._-]+", args.tag):
        raise FeedError(f"Invalid --tag value: {args.tag!r}")

    products_dir = args.products_dir.resolve()
    output_dir = args.output_dir.resolve()
    if not products_dir.is_dir():
        raise FeedError(f"Products directory does not exist: {products_dir}")

    output_dir.mkdir(parents=True, exist_ok=True)

    release_base_url = f"https://github.com/{args.repository}/releases/download/{args.tag}"
    repository_url = f"https://github.com/{args.repository}"

    system_names = collect_system_names(products_dir)
    cores = collect_cores(products_dir, output_dir, release_base_url, system_names)

    if args.expected_cores is not None and len(cores) != args.expected_cores:
        raise FeedError(
            f"Expected {args.expected_cores} cores but found {len(cores)} "
            f"in {products_dir}"
        )

    staging_root = Path(tempfile.mkdtemp(prefix="openemu-core-feed-"))
    try:
        package_cores(cores, output_dir, staging_root)
    finally:
        shutil.rmtree(staging_root, ignore_errors=True)

    for core in cores:
        write_appcast(core, output_dir, repository_url)
    write_manifest(cores, output_dir)

    print(
        f"Generated core feed for {len(cores)} cores "
        f"(repository={args.repository}, tag={args.tag})"
    )
    for core in sorted(cores, key=lambda value: value.identifier):
        systems_summary = ", ".join(
            f"{system_identifier}={system_name}"
            for system_identifier, system_name in core.systems
        )
        print(
            f"  {core.identifier} ({core.name}): version={core.version} "
            f"shortVersion={core.short_version or '-'} "
            f"minOS={core.minimum_system_version} arch=arm64"
        )
        print(f"    appcast: {core.appcast_filename} -> {core.appcast_url}")
        print(
            f"    archive: {core.zip_filename} ({core.zip_size} bytes) "
            f"-> {core.zip_url}"
        )
        print(f"    systems: {systems_summary}")
    print(
        "Patched SUFeedURL in staged plugin copies only and re-signed them ad-hoc; "
        "source plugin bundles were not modified."
    )
    print(f"Manifest: {output_dir / 'oecores.xml'} ({len(cores)} cores)")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except FeedError as exc:
        print(f"error: {exc}", file=sys.stderr)
        sys.exit(1)
