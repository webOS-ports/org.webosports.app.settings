#!/usr/bin/env python3
# (c) 2026 Herman van Hazendonk <github.com@herrie.org>
#
# This program is free software: you can redistribute it and/or modify it
# under the terms of the GNU General Public License version 3, as published
# by the Free Software Foundation.
#
# Generates src/qml/SettingsIndex.js: the list of individual settings the
# unified app's search looks through, one entry per on-page label, grounded in
# the real page sources so nothing is invented. Run it after adding or
# renaming a setting:
#
#     python3 tools/gen-settings-index.py
#
# It reads the category list from src/qml/SettingsModel.js (appId -> source
# page), then pulls every literal `label:` (a LabelAndValue / LabelAndSwitch /
# ... row) and GroupBox `title:` (a group heading) out of each page. Only
# literal strings are taken; a label bound to a value or variable cannot be
# searched for and is skipped. The Testing/dev category is left out.

import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
QML = os.path.join(HERE, "..", "src", "qml")
MODEL = os.path.join(QML, "SettingsModel.js")
OUT = os.path.join(QML, "SettingsIndex.js")

# One category entry of SettingsModel.js (a single-line object literal).
ENTRY = re.compile(
    r'\{\s*appId:\s*"(?P<appId>[^"]+)"'
    r'.*?source:\s*"(?P<source>[^"]+)"'
    r'(?P<rest>[^}]*)\}'
)
# A literal label:/title: "..." (double or single quoted).
LABEL = re.compile(r'\b(?:label|title)\s*:\s*"([^"]+)"'
                   r"|\b(?:label|title)\s*:\s*'([^']+)'")


def read(path):
    with open(path, "r", encoding="utf-8") as fh:
        return fh.read()


def categories():
    text = read(MODEL)
    cats = []
    for m in ENTRY.finditer(text):
        if "dev:" in m.group("rest") and "true" in m.group("rest"):
            continue  # Testing-only, never in the shipped search
        cats.append((m.group("appId"), m.group("source")))
    return cats


def labels_of(source):
    path = os.path.join(QML, source)
    if not os.path.isfile(path):
        print("  ! missing page: %s" % source, file=sys.stderr)
        return []
    out, seen = [], set()
    for m in LABEL.finditer(read(path)):
        label = m.group(1) if m.group(1) is not None else m.group(2)
        label = label.strip()
        if label and label not in seen:
            seen.add(label)
            out.append(label)
    return out


def main():
    cats = categories()
    blocks, total = [], 0
    for appId, source in cats:
        labels = labels_of(source)
        total += len(labels)
        items = ",\n".join('        %s' % js_string(x) for x in labels)
        blocks.append('    %s: [\n%s\n    ]' % (js_string(appId), items)
                      if labels else '    %s: []' % js_string(appId))
    body = ",\n".join(blocks)

    out = HEADER + "var items = {\n" + body + "\n};\n" + FOOTER
    with open(OUT, "w", encoding="utf-8") as fh:
        fh.write(out)
    print("Wrote %s: %d labels across %d categories"
          % (os.path.relpath(OUT), total, len(cats)))


def js_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


HEADER = '''/*
 * (c) 2026 Herman van Hazendonk <github.com@herrie.org>
 *
 * This program is free software: you can redistribute it and/or modify it
 * under the terms of the GNU General Public License version 3, as published
 * by the Free Software Foundation.
 *
 * This program is distributed in the hope that it will be useful, but
 * WITHOUT ANY WARRANTY; without even the implied warranties of
 * MERCHANTABILITY, SATISFACTORY QUALITY, or FITNESS FOR A PARTICULAR
 * PURPOSE.  See the GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License along
 * with this program.  If not, see <http://www.gnu.org/licenses/>.
 */

.pragma library

/*
 * GENERATED - do not edit by hand. Run tools/gen-settings-index.py to rebuild.
 *
 * The individual settings the unified app's search looks through: for each
 * category appId, the on-page labels and group headings taken straight from
 * that page's QML. The label is both what is shown in a result and the key the
 * page scrolls to (Common/BasePage.scrollToItem), so it must match the page.
 */

'''

FOOTER = '''
/*
 * Every { appId, label } whose label contains the query (case-folded). Ordered
 * by appId as above, then by the order the labels appear on the page.
 */
function search(query) {
    var q = (query || "").toLowerCase().trim();
    var out = [];
    if (q === "")
        return out;
    for (var appId in items) {
        var labels = items[appId];
        for (var i = 0; i < labels.length; i++) {
            if (labels[i].toLowerCase().indexOf(q) !== -1)
                out.push({ "appId": appId, "label": labels[i] });
        }
    }
    return out;
}

// The labels indexed for one category (for the tests).
function labelsFor(appId) {
    return items[appId] || [];
}
'''


if __name__ == "__main__":
    main()
