---
name: feedback-writing
description: "Writing style and document structure preferences for this project's documentation"
metadata: 
  node_type: memory
  type: feedback
  originSessionId: f38f1edf-87dc-4463-98ef-c6bf88076ad4
---

Use plain language and simple words throughout all documentation. Short sentences, everyday verbs, no jargon.

**Why:** Documents are written for application teams, not architects. Overly technical language was flagged and corrected early in the project.

**How to apply:** Default to plain language on every ticket. If in doubt, simplify.

---

Target platform is **Confluence**. Structure documents with headings, tables, and info panels (blockquotes in markdown drafts).

**Why:** Confirmed by user when asked about documentation platform.

**How to apply:** Use Confluence-compatible structure — headings, tables, and `> blockquote` for info panels.

---

Stage detail sections must always include explicit **Monitoring** and **Backup** subsections, even when the answer is "None at this stage."

**Why:** User requested clear separation between monitoring and backup after an early draft mixed them together.

**How to apply:** In every stage description (Bronze through Platinum), always write both `**Monitoring:**` and `**Backup:**` as named fields, never omit them.
