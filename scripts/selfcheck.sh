#!/bin/sh
# Compiles the Foundation-only cover maths, crop maths, username rule, story maths and finish span with their checks and runs them.
set -e
cd "$(dirname "$0")/.."
swiftc PaperBoxd/Components/CoverMath.swift PaperBoxd/Components/CropMath.swift PaperBoxd/Models/Username.swift PaperBoxd/Components/StoryMath.swift PaperBoxd/Features/BookDetail/FinishSpan.swift scripts/selfcheck/main.swift -o "${TMPDIR:-/tmp}/pbcheck"
"${TMPDIR:-/tmp}/pbcheck"
