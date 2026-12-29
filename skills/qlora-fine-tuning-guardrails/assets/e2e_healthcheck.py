#!/usr/bin/env python3
"""
Automated Multi-Turn Conversational Healthcheck
Enforces Gate 5 of the qlora-fine-tuning-guardrails skill.

Checks, per run:
- 5 consecutive turns against the endpoint with the full history sent each time.
- Non-empty answers.
- Lexical diversity (unique words / total words) >= --min-diversity (default 0.45).
- Average generation throughput >= --min-speed words/s (default 15).
- Absence of looping: no 3-word sequence exceeds 30% of all 3-grams.
Semantic memory of earlier turns is not judged automatically; inspect the transcript.
"""
import argparse
import json
import re
import sys
import time
import urllib.request
import urllib.error

TEST_DIALOGUE = [
    "Hola, ¿cómo estás?",
    "Tengo un problema: el carro me recalienta subiendo la autopista.",
    "¿Y qué repuesto le compro para resolver eso?",
    "¿Pero cuánto me va a costar esa broma?",
    "Listo compa, gracias por la ayuda."
]

def parse_args():
    parser = argparse.ArgumentParser(description="Multi-turn E2E conversational QA test for inference endpoints.")
    parser.add_argument("--url", default="http://127.0.0.1:8090/v1/chat/completions", help="Endpoint URL (default: http://127.0.0.1:8090/v1/chat/completions)")
    parser.add_argument("--model", default="local-model", help="Model alias served by the endpoint (default: local-model)")
    parser.add_argument("--min-diversity", type=float, default=0.45, help="Minimum unique-word ratio (default: 0.45)")
    parser.add_argument("--min-speed", type=float, default=15.0, help="Minimum average throughput in words/s (default: 15)")
    parser.add_argument("--timeout", type=float, default=30.0, help="Per-request timeout in seconds (default: 30)")
    return parser.parse_args()

def main():
    args = parse_args()
    print("=" * 60)
    print("🤖 AUTOMATED MULTI-TURN E2E HEALTHCHECK")
    print(f"🌐 Target: {args.url} (Model: {args.model})")
    print("=" * 60)

    history = []
    total_tokens = 0
    total_time = 0.0
    assistant_msgs = []

    for i, user_msg in enumerate(TEST_DIALOGUE, 1):
        print(f"\n[Turn {i}/5] User: {user_msg}")
        history.append({"role": "user", "content": user_msg})

        payload = {
            "model": args.model,
            "messages": history,
            "temperature": 0.7,
            "max_tokens": 150
        }

        req = urllib.request.Request(
            args.url,
            data=json.dumps(payload).encode("utf-8"),
            headers={"Content-Type": "application/json"}
        )

        t0 = time.time()
        try:
            with urllib.request.urlopen(req, timeout=args.timeout) as resp:
                data = json.loads(resp.read().decode("utf-8"))
        except Exception as e:
            print(f"❌ Connection or Inference Error: {e}")
            sys.exit(1)
        elapsed = time.time() - t0

        try:
            bot_msg = (data["choices"][0]["message"]["content"] or "").strip()  # null counts as empty
        except (KeyError, IndexError, TypeError, AttributeError):
            print("❌ FAILED: Response is not an OpenAI-compatible chat completion.")
            sys.exit(1)
        history.append({"role": "assistant", "content": bot_msg})
        assistant_msgs.append(bot_msg)

        tokens = len(bot_msg.split())
        total_tokens += tokens
        total_time += elapsed
        speed = tokens / elapsed if elapsed > 0 else 0

        print(f"🤖 Bot: {bot_msg[:100]}..." if len(bot_msg) > 100 else f"🤖 Bot: {bot_msg}")
        print(f"⏱️ {elapsed:.2f}s | ~{tokens} words | {speed:.1f} words/s")

        if len(bot_msg) < 5:
            print("❌ FAILED: Bot returned empty or truncated response.")
            sys.exit(2)

    avg_speed = total_tokens / total_time if total_time > 0 else 0

    # Diversity audit across the conversation
    words = re.findall(r"\w+", " ".join(assistant_msgs).lower())
    unique_ratio = len(set(words)) / len(words) if words else 0

    # Loop audit: share of the most repeated 3-word sequence
    shingles = [tuple(words[i:i + 3]) for i in range(max(0, len(words) - 2))]
    top_share = 0.0
    if shingles:
        from collections import Counter
        top_share = Counter(shingles).most_common(1)[0][1] / len(shingles)

    print("\n" + "=" * 60)
    print(f"📊 SUMMARY: 5 turns completed in {total_time:.2f}s ({total_tokens} total words, {avg_speed:.1f} words/s)")
    print(f"🔤 Lexical Diversity: {unique_ratio:.1%} unique words (minimum: {args.min_diversity:.0%})")
    print(f"🔁 Top 3-word sequence share: {top_share:.1%} (maximum: 30%)")

    failed = False
    if unique_ratio < args.min_diversity:
        print(f"❌ FAILED: Response diversity too low (model is looping / repeating phrases): {unique_ratio:.1%} < {args.min_diversity:.0%}.")
        failed = True
    if avg_speed < args.min_speed:
        print(f"❌ FAILED: Throughput too low: {avg_speed:.1f} words/s < {args.min_speed:.1f} words/s.")
        failed = True
    if top_share > 0.30:
        print(f"❌ FAILED: Repeated 3-word sequence covers {top_share:.1%} of the conversation (looping).")
        failed = True
    if failed:
        sys.exit(3)

    print("✅ E2E MULTI-TURN HEALTHCHECK PASSED!")
    print("=" * 60)
    sys.exit(0)

if __name__ == "__main__":
    main()
