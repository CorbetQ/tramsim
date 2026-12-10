"""Exercise the actual release predicates without needing a GitHub runner or YAML dependency."""
import ast
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RELEASE = (ROOT / ".github/workflows/release.yml").read_text()
ANGERS = (ROOT / ".github/workflows/angers.yml").read_text()
BRANCH = "refs/heads/codex/angers-digital-twin"


def block(text, job):
    match = re.search(r"^  " + re.escape(job) + r":\n(.*?)(?=^  [A-Za-z_][\w-]*:|\Z)", text, re.M | re.S)
    if not match:
        raise AssertionError("Missing workflow job " + job)
    return match.group(1)


def condition(text, job):
    match = re.search(r"^    if: (.+)$", block(text, job), re.M)
    if not match:
        raise AssertionError("Missing explicit condition for " + job)
    return match.group(1)


def evaluate(expression, context):
    # Interpret only the boolean/comparison subset used by these job predicates.
    expression = re.sub(r"\b(?:github|inputs|needs)\.[\w.]+", lambda match: repr(context[match.group()]), expression)
    expression = expression.replace("cancelled()", repr(context.get("cancelled", False)))
    expression = expression.replace("&&", " and ").replace("||", " or ")
    expression = re.sub(r"!(?!=)", " not ", expression)
    parsed = ast.parse(expression.strip(), mode="eval")
    allowed = (ast.Expression, ast.BoolOp, ast.And, ast.Or, ast.UnaryOp, ast.Not, ast.Compare, ast.Eq, ast.NotEq, ast.Constant)
    if any(not isinstance(node, allowed) for node in ast.walk(parsed)):
        raise AssertionError("Unexpected predicate syntax")
    return bool(eval(compile(parsed, "<workflow-predicate>", "eval"), {"__builtins__": {}}, {}))


class AngersCiRoutingTests(unittest.TestCase):
    def test_release_tag_is_unique_across_direct_and_reusable_workflows(self):
        publication = block(ANGERS, "publish")
        tag = re.search(r"^          tag_name: (.+)$", publication, re.M).group(1)
        self.assertIn("github.run_id", tag)
        self.assertNotIn("github.run_number", tag)

    def context(self, ref=BRANCH, preview=False, event="workflow_dispatch", build="skipped", publish=False):
        return {"github.ref": ref, "github.head_ref": "", "github.base_ref": "", "github.event_name": event, "inputs.rolling_stock_preview": preview,
                "needs.build.result": build, "needs.windows.result": "skipped" if build == "skipped" else "success",
                "inputs.publish": publish, "inputs.full_legacy_tests": True,
                "needs.audit.result": "success", "needs.render.result": "success"}

    def test_angers_branch_never_builds_or_publishes_france(self):
        for preview in (False, True):
            for event in ("workflow_dispatch", "push"):
                with self.subTest(preview=preview, event=event):
                    context = self.context(preview=preview, event=event)
                    self.assertTrue(evaluate(condition(RELEASE, "angers"), context))
                    self.assertFalse(evaluate(condition(RELEASE, "stock_preview"), context))
                    self.assertFalse(evaluate(condition(RELEASE, "build"), context))
                    self.assertFalse(evaluate(condition(RELEASE, "publish"), context))
        self.assertRegex(block(RELEASE, "windows"), r"needs:\s*build")
        self.assertNotRegex(block(RELEASE, "windows"), r"(?m)^    if:.*always\(\)")

    def test_2027_pc_branch_has_dedicated_windows_build(self):
        for ref, head, base in (("refs/heads/feature/tramsim-angers-2027", "", ""),
                                ("refs/pull/42/merge", "feature/tramsim-angers-2027", "main"),
                                ("refs/pull/42/merge", "topic", "feature/tramsim-angers-2027")):
            ctx = self.context(ref=ref, event="pull_request" if head else "workflow_dispatch")
            ctx.update({"github.head_ref": head, "github.base_ref": base})
            self.assertFalse(evaluate(condition(RELEASE, "build"), ctx))
            self.assertFalse(evaluate(condition(RELEASE, "stock_preview"), ctx))
        desktop = (ROOT / ".github/workflows/angers-2027.yml").read_text()
        self.assertIn("windows-11-arm", desktop)
        self.assertIn("windows-latest", desktop)
        self.assertNotIn("setup-java", desktop)

    def test_other_branches_retain_normal_build_and_stock_preview(self):
        for ref in ("refs/heads/ccr-73402276-ntwr5h", "refs/heads/main", "refs/heads/codex/windows-arm64-installer-fix"):
            for preview in (False, True):
                context = self.context(ref=ref, preview=preview, build="success")
                self.assertFalse(evaluate(condition(RELEASE, "angers"), context))
                self.assertEqual(evaluate(condition(RELEASE, "stock_preview"), context), preview)
                self.assertEqual(evaluate(condition(RELEASE, "build"), context), not preview)
            context = self.context(ref=ref, event="push", build="success")
            self.assertTrue(evaluate(condition(RELEASE, "build"), context))
            self.assertFalse(evaluate(condition(RELEASE, "stock_preview"), context))

    def test_reusable_build_and_publication_follow_explicit_input(self):
        self.assertIn("  workflow_call:\n", ANGERS)
        self.assertIn("uses: ./.github/workflows/angers.yml", block(RELEASE, "angers"))
        self.assertIn("secrets: inherit", block(RELEASE, "angers"))
        self.assertIn("inputs.angers_publish", block(RELEASE, "angers"))
        self.assertIn("inputs.angers_full_legacy_tests", block(RELEASE, "angers"))
        for event in ("workflow_dispatch", "workflow_call"):
            for publish in (False, True):
                context = self.context(event=event, publish=publish, build="success")
                self.assertTrue(evaluate(condition(ANGERS, "build"), context))
                self.assertEqual(evaluate(condition(ANGERS, "publish"), context), publish)
        self.assertFalse(evaluate(condition(ANGERS, "build"), self.context(event="push")))
        self.assertRegex(block(ANGERS, "publish"), r"needs:\s*\[audit, render, build, windows\]")

    def test_build_can_overlap_audit_but_release_waits_for_each_gate(self):
        self.assertNotRegex(block(ANGERS, "build"), r"(?m)^    needs:")
        publish_if = condition(ANGERS, "publish")
        context = self.context(build="success", publish=True)
        for job in ("audit", "build", "windows", "render"):
            for result in ("skipped", "failure", "cancelled"):
                with self.subTest(job=job, result=result):
                    self.assertFalse(evaluate(publish_if, {**context, f"needs.{job}.result": result}))
        quick = {**context, "inputs.full_legacy_tests": False, "needs.render.result": "skipped"}
        self.assertTrue(evaluate(publish_if, quick))
        self.assertFalse(evaluate(publish_if, {**quick, "cancelled": True}))
        self.assertFalse(evaluate(condition(ANGERS, "render"), quick))
        self.assertTrue(evaluate(condition(ANGERS, "render"), context))
        self.assertFalse(evaluate(condition(ANGERS, "render"), self.context(event="push")))


if __name__ == "__main__":
    unittest.main()
