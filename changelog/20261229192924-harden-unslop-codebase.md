# Harden unslop-codebase after review

- Isolated the scratch-copy script, because a planted module in the audited repo could run during the copy.
- Added more secret file names, such as Terraform state and Docker logins, because agents could read and copy them.
- Test runs on code the user does not trust now need a sandbox, because clearing the environment hides neither the home folder nor other processes.
- The final step compares source hashes again, because an agent can edit a file after the merge.
- Readers describe manifest, config and docs edits in the claim text, because claims on those files were deleted.
- Added tests for claims in two files, and for the commands inside the briefs.
