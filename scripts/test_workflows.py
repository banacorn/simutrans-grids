"""Tests for the GitHub workflows, which only read their files."""

import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent


class WorkflowsTest(unittest.TestCase):
    def setUp(self):
        self.text = "".join(path.read_text() for path in sorted((REPO / ".github/workflows").glob("*.y*ml")))

    def test_actions(self):
        """Each action is pinned to a commit, because a tag can move to other code."""
        actions = re.findall(r"\buses:\s+(\S+)", self.text)
        self.assertEqual([action for action in actions
                          if not action.startswith("./") and not re.search(r"@[0-9a-f]{40}$", action)], [])

    def test_npm(self):
        """The packages come from the lockfile, which has a checksum of each one."""
        self.assertEqual(re.findall(r"npm .*", self.text), ["npm ci --ignore-scripts"])


if __name__ == "__main__":
    unittest.main()
