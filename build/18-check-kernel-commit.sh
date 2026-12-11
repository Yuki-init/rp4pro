#!/bin/bash
cd /root/rp4/linux
git fetch -q --shallow-since=2026-10-01 origin rp4pro-combined 2>&1 | tail -2
git cat-file -t 4be532176 2>/dev/null || git fetch -q origin 4be532176 2>&1 | tail -1
if git merge-base --is-ancestor 4be532176 HEAD 2>/dev/null; then echo "4be532176 IS in our kernel (HEAD $(git rev-parse --short HEAD))"; else echo "4be532176 NOT an ancestor of HEAD"; fi
git log -1 --format='%h %cd %s' 4be532176 2>/dev/null
git log --oneline -8 HEAD
