#!/bin/bash
cd /root/rp4 && du -sh --apparent-size * 2>/dev/null | sort -h
git -C linux rev-parse HEAD; git -C linux rev-parse --is-shallow-repository
