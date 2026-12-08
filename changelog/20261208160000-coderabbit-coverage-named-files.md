# CodeRabbit coverage check counts named files only

- The `setup-aiengineering` CodeRabbit coverage check now builds its untracked half from the files named in `git add -N`, not from every untracked file.
- Why: the lens uploads only named files, so the old list marked every unnamed scratch file as missed and the lens read `partial` on most runs.
- Other untracked files are now reported as not uploaded, never as missed.
