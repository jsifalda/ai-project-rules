# Close gaps in the `/ship-pr` Verification step

- The ship stops when a `## Verification` bullet is still the `- ...` placeholder, because a pasted template passed as a record.
- On GitLab, a failed create no longer reports or comments on a closed or merged MR, because that hid the missing MR.
- The changed-file list starts at the branch point and includes untracked files, so a branch behind the default branch lists only its own work.
- The block tests now cover a follow-up push, the PR or MR that gets the comment, and the owner lookup on a fork, because a break there passed unseen.
