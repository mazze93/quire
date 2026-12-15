---
title: "Class Closure"
subtitle: "A teaching case in verification"
---
# When two readers agree

A chapter index and a print preview both report two chapters. Can a reader conclude that the manuscript has exactly two chapters?

This teaching case uses invented measurements and a real editor test. It contains no private research data.

# Policy

A first-level Markdown heading begins a chapter. Inside a fenced code example the same characters are literal text.

# A counterexample

~~~markdown
# This belongs inside a sample
~~~

The line inside the sample must not enter the contents list.

# Measurements

| Reader | Count | Basis |
| --- | --- | --- |
| Index | 2 | Illustrative |
| Preview | 2 | Illustrative |

# Interpretation

The readings agree. Neither reader used an independently labeled reference. The readings alone cannot establish accuracy.[^policy]

[^policy]: The expected result must come from the stated chapter policy.

# Experiment

Change only the length of the fence. Repeat with a tilde fence and a backtick fence. Record the exact headings each reader found.

# Decision

Keep a hand-labeled test alongside the shared parser. A shared implementation can make two incorrect results identical.

# Appendix A · What to preserve

Keep the source bytes, expected chapter names, parser version and observed results together.

# Appendix B · Open question

How should an editor present an unfinished fence while a writer is still typing?
