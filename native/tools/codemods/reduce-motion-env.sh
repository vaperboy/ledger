#!/bin/bash
# Points every view's Reduce Motion read at the shared environment value; running it again changes nothing.
set -e
root="${1:-native/App/Ledger}"
grep -rl 'accessibilityReduceMotion) private var reduceMotion' "$root" | grep -v ReduceMotionSource.swift | xargs -r sed -i 's/@Environment(\\.accessibilityReduceMotion) private var reduceMotion/@Environment(\\.ledgerReduceMotion) private var reduceMotion/'
