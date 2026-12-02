# Fix hotspot metrics and GitLab window in improve-project-workflows

- Complexity now sums indent width per file, then divides by 4 once. Files with 2-space indents no longer score 0.
- Coupling degree now counts each file over the same non-bulk commits as the shared count. Bulk commits no longer lower the degree.
- The GitLab review step now skips MRs merged before the 12-month window.
- Why: PR review found these defects before merge.
