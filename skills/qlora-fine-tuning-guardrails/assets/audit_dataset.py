#!/usr/bin/env python3
"""
Synthetic Dataset Entropy & Anti-Monotony Auditor
Enforces Gate 1 of the qlora-fine-tuning-guardrails skill.
"""
import argparse
import json
import re
import sys
import unicodedata
from collections import Counter
from pathlib import Path

def percentage(text: str) -> float:
    value = float(text)
    if not 0 <= value <= 100:  # also rejects NaN, which would disable every comparison
        raise argparse.ArgumentTypeError(f"must be between 0 and 100, got {text}")
    return value

def parse_args():
    parser = argparse.ArgumentParser(description="Audit fine-tuning datasets for mode collapse and monotony.")
    parser.add_argument("--dataset", required=True, type=Path, help="Path to JSON dataset (Alpaca, ShareGPT or OpenAI messages format)")
    parser.add_argument("--max-prefix-pct", type=percentage, default=10.0, help="Maximum allowed percentage for the top 3-word prefix (default: 10.0%%)")
    parser.add_argument("--min-samples", type=int, default=100, help="Minimum required samples (default: 100)")
    parser.add_argument("--max-empty-pct", type=percentage, default=5.0, help="Maximum percentage of empty, null or punctuation-only outputs, over all outputs (default: 5.0%%)")
    parser.add_argument("--min-useful-pct", type=percentage, default=50.0, help="Minimum percentage of outputs with at least 3 words, over all outputs (default: 50.0%%)")
    return parser.parse_args()

def as_text(value) -> str:
    return "" if value is None else str(value).strip()

def extract_outputs(data: list) -> list[str]:
    """Every assistant output, including empty ones: a null or missing reply counts as empty."""
    outputs = []
    for n, item in enumerate(data):
        if isinstance(item, dict) and "output" in item:  # Alpaca
            outputs.append(as_text(item["output"]))
            continue
        turns = None
        if isinstance(item, dict):
            turns = item.get("conversations", item.get("messages"))  # ShareGPT / OpenAI
        if not isinstance(turns, list) or not all(isinstance(t, dict) for t in turns):
            print(f"❌ Error: unsupported format at item {n}. Expected 'output', 'conversations' or 'messages'.")
            sys.exit(1)
        replies = [as_text(t.get("value", t.get("content"))) for t in turns
                   if t.get("from", t.get("role")) in ("gpt", "assistant")]
        outputs.extend(replies or [""])
    return outputs

def words(text: str) -> list[str]:
    """Lowercase words without accents, so 'Está listo' and 'esta listo' share a prefix."""
    folded = unicodedata.normalize("NFKD", text.lower())
    found = re.findall(r"\w+", "".join(c for c in folded if not unicodedata.combining(c)))
    return [w for w in found if w.strip("_")]  # "___" is punctuation, not a word

def main():
    args = parse_args()
    if not args.dataset.exists():
        print(f"❌ Error: Dataset file not found: {args.dataset}")
        sys.exit(1)

    with open(args.dataset, "r", encoding="utf-8") as f:
        data = json.load(f)

    if not isinstance(data, list):
        print("❌ Error: Dataset must be a JSON array of objects.")
        sys.exit(1)

    total_samples = len(data)
    outputs = extract_outputs(data)

    print("=" * 60)
    print("🔍 DATASET ENTROPY & MONOTONY AUDIT")
    print(f"📁 File: {args.dataset.name}")
    print(f"📊 Total items: {total_samples} | Extracted outputs: {len(outputs)}")
    print("=" * 60)

    if total_samples < args.min_samples:
        print(f"❌ FAILED: Dataset has {total_samples} samples, required minimum is {args.min_samples}.")
        sys.exit(1)

    # 1. Empty and useful shares are measured over ALL outputs; prefixes over the non-empty ones
    #    (short repeated replies count too).
    word_lists = [w for w in map(words, outputs) if w]
    if not word_lists:
        print("❌ FAILED: Dataset has no non-empty assistant outputs.")
        sys.exit(1)
    prefixes = [" ".join(w[:3]) for w in word_lists]
    counts_3g = Counter(prefixes)
    top_3g, top_count = counts_3g.most_common(1)[0]
    top_pct = (top_count / len(prefixes)) * 100
    useful = sum(1 for w in word_lists if len(w) >= 3)
    useful_pct = (useful / len(outputs)) * 100
    empty = len(outputs) - len(word_lists)
    empty_pct = (empty / len(outputs)) * 100

    print(f"\n[Prefix Analysis] Top 3-word prefix: '{top_3g}'")
    print(f"  Count: {top_count} / {len(prefixes)} ({top_pct:.1f}%) | Limit: <= {args.max_prefix_pct:.1f}%")
    print(f"[Empty outputs] {empty} / {len(outputs)} ({empty_pct:.1f}%) | Limit: <= {args.max_empty_pct:.1f}%")
    print(f"[Useful outputs] >= 3 words: {useful} / {len(outputs)} ({useful_pct:.1f}%) | Minimum: >= {args.min_useful_pct:.1f}%")

    print("\nTop 5 most frequent 3-word prefixes:")
    for prefix, count in counts_3g.most_common(5):
        pct = (count / len(prefixes)) * 100
        print(f"  - '{prefix}': {count} ({pct:.1f}%)")

    # 2. Length variation check
    lengths = [len(o.split()) for o in outputs]
    avg_len = sum(lengths) / len(lengths) if lengths else 0
    min_len, max_len = min(lengths) if lengths else 0, max(lengths) if lengths else 0
    print(f"\n[Length Distribution] Avg: {avg_len:.1f} words | Min: {min_len} | Max: {max_len}")

    # Final verdict
    print("\n" + "=" * 60)
    if top_pct > args.max_prefix_pct:
        print(f"❌ AUDIT FAILED: Prefix repetition of {top_pct:.1f}% exceeds limit of {args.max_prefix_pct:.1f}%.")
        print("⚠️ Mode collapse risk: Rebalance your dataset before training!")
        sys.exit(2)
    elif empty_pct > args.max_empty_pct:
        print(f"❌ AUDIT FAILED: {empty_pct:.1f}% of outputs are empty, null or punctuation only (limit {args.max_empty_pct:.1f}%).")
        sys.exit(2)
    elif useful_pct < args.min_useful_pct:
        print(f"❌ AUDIT FAILED: Only {useful_pct:.1f}% of outputs have >= 3 words (minimum {args.min_useful_pct:.1f}%).")
        print("⚠️ Too many empty or degenerate responses; rebalance your dataset before training!")
        sys.exit(2)
    else:
        print(f"✅ AUDIT PASSED: Prefix repetition ({top_pct:.1f}%) is within safe bounds (<= {args.max_prefix_pct:.1f}%).")
        print("=" * 60)
        sys.exit(0)

if __name__ == "__main__":
    main()
