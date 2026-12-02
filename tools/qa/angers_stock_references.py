#!/usr/bin/env python3
"""Offline audit of twenty distinct, licensed Angers 302/305 photographs.

Existing local photos/contact sheets are reused. The checked Commons metadata
records identify each original by page ID and original SHA1; contact-sheet
hashes are evidence artifacts, never distinct-photo identifiers. Photographs
remain documentation and do not become model textures. No network/paid API.
"""
import argparse
import copy
import hashlib
import json
from pathlib import Path
import re
import sys
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[2]
DIRECTORY = Path("docs/angers-twin/stock-references")


def load(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def local(root, name):
    path = (root / name).resolve()
    if not path.is_relative_to(root.resolve()):
        raise ValueError("reference artifact outside repository")
    return path


def permitted_license(record):
    url = urlparse(record.get("license_url", ""))
    name = record.get("license", "")
    return (url.hostname == "creativecommons.org" and url.scheme in ("http", "https")
            and (name == "CC0" and url.path.startswith("/publicdomain/zero/")
                 or bool(re.fullmatch(r"CC BY(?:-SA)? [1-4]\.0", name)) and bool(re.match(r"/licenses/by(?:-sa)?/", url.path))))


def validate(root, selection, metadata):
    errors = []
    records = metadata.get("files", [])
    catalogue = {r["page_id"]: r for r in records}
    if len(catalogue) != len(records):
        errors.append("duplicate_metadata_page_id")
    seen_originals, family_counts = set(), {}
    for family, data in selection["families"].items():
        ids, eligible = set(), 0
        for ref in data["references"]:
            identity = ref["page_id"]
            tag = f"{family}:{identity}"
            if identity in ids:
                errors.append("duplicate_photo:" + tag)
            ids.add(identity)
            info = catalogue.get(identity)
            if info is None:
                errors.append("missing_metadata:" + tag)
                continue
            original = info.get("original_sha1", "")
            if not re.fullmatch("[0-9a-f]{40}", original):
                errors.append("invalid_original_sha1:" + tag)
            elif original in seen_originals:
                errors.append("duplicate_original:" + tag)
            seen_originals.add(original)
            if not permitted_license(info):
                errors.append("unlicensed_or_restricted:" + tag)
            if not info.get("author") or not info.get("capture_date"):
                errors.append("missing_author_or_capture_date:" + tag)
            if urlparse(info.get("page_url", "")).hostname != "commons.wikimedia.org":
                errors.append("missing_commons_provenance:" + tag)
            review = ref.get("review", {})
            artifact = local(root, review.get("proof_path", ""))
            if not artifact.is_file() or sha(artifact) != review.get("proof_sha256"):
                errors.append("missing_or_changed_local_proof:" + tag)
            if review.get("method") not in ("direct_photo", "labelled_contact_sheet"):
                errors.append("missing_visual_review:" + tag)
            if review.get("method") == "labelled_contact_sheet" and review.get("contact_sheet_label_id") != identity:
                errors.append("unidentified_contact_sheet_photo:" + tag)
            if not ref.get("angle") or ref.get("subject") != "authentic_photo_of_Angers_stock":
                errors.append("unreviewed_subject_or_angle:" + tag)
            if permitted_license(info):
                eligible += 1
        family_counts[family] = eligible
        if eligible < data["reference_minimum"]:
            errors.append("below_minimum:" + family)
    downloads = selection["new_image_downloads"]
    if len(downloads["files"]) > min(downloads["maximum_files"], 20):
        errors.append("image_download_count_budget_exceeded")
    downloaded = 0
    for item in downloads["files"]:
        path = local(root, item["path"])
        if not path.is_file() or path.stat().st_size != item["bytes"]:
            errors.append("new_image_size_changed:" + item["path"])
        downloaded += item["bytes"]
    if downloaded > min(downloads["maximum_bytes"], 10000000):
        errors.append("image_download_bytes_budget_exceeded")
    return errors, family_counts


def model_inventory(root, family, data):
    path = local(root, data["composition"])
    composition = load(path)
    layout, parts = composition["layout"], composition["parts"]
    doors = [parts[role]["plan"].get("doors", []) for role in layout]
    opening_counts = [len(d) for d in doors]
    leaves = [[d["leaves"] for d in group] for group in doors]
    pantograph = composition.get("equipment", {}).get("pantograph", {})
    return {
        "family": family, "source": data["composition"], "source_sha256": sha(path),
        "evidence_type": "declared_current_kit_plan; not a new mesh measurement or calibrated photo fit",
        "module_layout": layout, "module_count": len(layout),
        "master_length_m": composition["master_length"], "module_lengths_m": composition["master_lengths"],
        "module_length_sum_m": round(sum(composition["master_lengths"]), 6),
        "width_m": composition["frame"]["width_m"], "height_m": composition["frame"]["height_m"],
        "generic_frame_length_m": composition["frame"]["length_m"],
        "openings_per_module_per_face": opening_counts, "leaves_per_opening_per_face": leaves,
        "openings_per_face": sum(opening_counts), "leaves_per_face": sum(sum(group) for group in leaves),
        "roof_items_per_module": [len(parts[role]["plan"].get("roof", [])) for role in layout],
        "pantograph_modules": [i for i, role in enumerate(layout) if parts[role].get("pantograph") or role == pantograph.get("role")],
        "pantograph_equipment_plan": pantograph,
        "front_profile": composition["nose_profile"],
        "expected_Angers_opening_pattern_matches": opening_counts == [1, 2, 0, 2, 1],
        "expected_end_leaves_match": leaves[0] == leaves[-1] == ([1] if family == "angers_302" else [2]),
        "proportions_status": "declared dimensions only; no calibrated photo/survey dimensions acquired",
        "roof_validation_status": "ground silhouettes visible; precise roof equipment layout unverified",
        "interior_validation_status": "302 interior photographs available" if family == "angers_302" else "openly licensed 305 interior missing; no transfer from 302 certified",
    }


def build_report(root, selection, metadata):
    errors, counts = validate(root, selection, metadata)
    metadata_path = local(root, selection["metadata"])
    if sha(metadata_path) != selection["metadata_sha256"]:
        errors.append("metadata_artifact_changed")
    catalogue = {r["page_id"]: r for r in metadata["files"]}
    families = {}
    for family, data in selection["families"].items():
        families[family] = {
            "variant": data["variant"], "distinct_eligible_photographs": counts[family],
            "references": [{**catalogue[r["page_id"]], **r} for r in data["references"] if r["page_id"] in catalogue],
            "model": model_inventory(root, family, data), "limitations": data["limitations"],
        }
    history = [{"path": p, "sha256": sha(local(root, p))} for p in selection["historical_sources"]]
    return {"schema": 1, "reviewed_at": selection["reviewed_at"], "scope": selection["scope"],
            "metadata_response_sha256": metadata["response_sha256"], "metadata_artifact_sha256": sha(metadata_path),
            "families": families, "historical_inputs": history,
            "excluded_private_references": [{"id": r["id"], "title": r["title"], "license": r["license"],
                                              "reason": "rights reserved; excluded from open photograph minimum and image redistribution"}
                                             for r in selection["excluded_private_references"]],
            "new_image_downloads": selection["new_image_downloads"], "errors": errors,
            "summary": {"eligible_per_family": counts, "distinct_originals": len({r["original_sha1"] for d in families.values() for r in d["references"]}),
                        "new_image_files": len(selection["new_image_downloads"]["files"]),
                        "new_image_bytes": sum(r["bytes"] for r in selection["new_image_downloads"]["files"]),
                        "photo_textures_added_to_game": 0, "metric_photo_calibration_performed": False,
                        "precise_roof_layout_certified": False, "errors": len(errors)}}


def self_test(root, selection, metadata):
    """Negative fixtures ensure that a copied crop or restricted image cannot pass."""
    tests = []
    bad = copy.deepcopy(selection)
    bad["families"]["angers_305"]["references"].append(copy.deepcopy(bad["families"]["angers_305"]["references"][0]))
    tests.append(("duplicate_original_rejected", any(e.startswith("duplicate_original:") for e in validate(root, bad, metadata)[0])))
    bad_meta = copy.deepcopy(metadata)
    bad_meta["files"][0]["license"] = "All rights reserved"
    tests.append(("restricted_license_rejected", any(e.startswith("unlicensed_or_restricted:") for e in validate(root, selection, bad_meta)[0])))
    bad = copy.deepcopy(selection)
    bad["families"]["angers_302"]["references"][0]["review"]["proof_sha256"] = "0" * 64
    tests.append(("changed_local_photo_rejected", any(e.startswith("missing_or_changed_local_proof:") for e in validate(root, bad, metadata)[0])))
    bad_meta = copy.deepcopy(metadata)
    bad_meta["files"][1]["original_sha1"] = bad_meta["files"][0]["original_sha1"]
    tests.append(("renamed_same_original_rejected", any(e.startswith("duplicate_original:") for e in validate(root, selection, bad_meta)[0])))
    return [{"test": name, "passed": passed} for name, passed in tests]


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--root", type=Path, default=ROOT)
    ap.add_argument("--output", type=Path)
    ap.add_argument("--self-test", action="store_true")
    args = ap.parse_args(argv)
    try:
        root = args.root.resolve()
        selection = load(root / DIRECTORY / "selection.json")
        metadata = load(local(root, selection["metadata"]))
        report = build_report(root, selection, metadata)
        if args.self_test:
            report["negative_fixture_checks"] = self_test(root, selection, metadata)
        if args.output:
            output = args.output.resolve()
            protected = {local(root, r["review"]["proof_path"]) for d in selection["families"].values() for r in d["references"]}
            protected.update([root / DIRECTORY / "selection.json", local(root, selection["metadata"])])
            protected.update(local(root, p) for p in selection["historical_sources"])
            protected.update(local(root, d["composition"]) for d in selection["families"].values())
            if output in protected:
                raise ValueError("report must not overwrite a source, photo or metadata artifact")
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_text(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False) + "\n", encoding="utf-8")
            print(json.dumps(report["summary"], ensure_ascii=False))
        else:
            print(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False))
        failed_tests = any(not r["passed"] for r in report.get("negative_fixture_checks", []))
        return int(bool(report["errors"]) or failed_tests)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        print(f"Stock reference audit failed: {exc}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
