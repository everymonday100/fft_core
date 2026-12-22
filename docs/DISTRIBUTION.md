# DISTRIBUTION — byte-preserving Git delivery

## VERIFY_AT_CONSUMPTION

A hash is authoritative only for the bytes actually consumed. Authoring
staging, Git blob and checkout are different carriers, and an EOL/encoding
conversion can be silent. Local staging gates cannot detect a conversion
that happens later on a user's machine. Post-publication audit must use the
published artifact with the machine's normal settings, not a specially
configured or previously verified copy.

This line learned the rule from three silent transformations:

1. PowerShell `*>` wrote UTF-16LE while a comparison helper read it as UTF-8.
2. Git on Windows with system `core.autocrlf=true` converted LF→CRLF on
   checkout of the first published tag.
3. A source staging directory is not evidence about the bytes delivered by a
   Git tag; only a fresh clone is.

## Why `* -text` is mandatory, not cosmetic

The payload manifest hashes exact bytes, not normalized text. The184 files in
the first published payload (package v1.0.0) split as follows under a standard
Windows checkout with `core.autocrlf=true`:

| Original byte class in frozen payload | Files | Under `core.autocrlf=true` |
|---|---:|---|
| pure LF (`\n` only) | 145 | **changed to CRLF → hash FAIL** |
| pure CRLF (`\r\n` only) | 37 | unchanged → hash OK |
| mixed LF + CRLF | 1 | unchanged → hash OK (`constraints/reference/fft_top_shell_demo/j6i.sdc`) |
| no newline bytes | 1 | unchanged → hash OK (`tools/regenerate/phase0/gate3_joint_schedule_dit.json`) |
| **total** | **184** | **39 OK / 145 bad** |

The39 "survivors" are therefore data, not chance: they already contained
CRLF/mixed endings or no EOL that Git could change. The per-file list, original
classification, sizes and SHA-256 are in
`docs/distribution_classification.json` (184 rows,39 `unchanged_under_autocrlf_true`).

`* -text` tells Git to treat **every** blob as raw bytes with no EOL
interpretation. It preserves the145 pure-LF files and also the37 pure-CRLF,
one mixed and one no-newline file. It is the only safe one-line policy here.

Do **not** "improve" it to `* text=auto` or `* text eol=lf`: those policies
normalize the38 files that contain CRLF/mixed text and would change their
payload blobs/hashes, breaking the accepted IP byte-identity. Fixing hashes
after a normalization would be a new payload, not a transport patch.

## Protected delivery metadata

The payload manifest is deliberately separate from Git transport policy:

- `.gitattributes` contains the literal rule `* -text` and is tracked by Git,
  but is **not** a payload-manifest entry. Adding it to the payload would make
  the approved manifest/package version change for a transport-only policy.
- `DISTRIBUTION_METADATA.sha256` is manifest-listed and pins the exact
  `.gitattributes` bytes:
  SHA-256 `346C0F70E0053053980ED52FC9E7C7E2E8B1795A366F78EA7FBC05D4929C8DA4`.
- `python sim/verify_manifest.py` verifies the payload `entries/ok/bad/missing`
  **and** asserts that `.gitattributes` exists, matches that hash, and
  contains the literal `* -text` rule. Deleting, changing or neutralizing the
  delivery policy makes verification FAIL even though payload hashes remain
 184/184.
- `.git` internals are ignored as Git metadata; `extra` is informational and
  never a gate. Versions and operating systems create different hook samples,
  refs and pack layouts. Gate criteria are ledger `entries`, `ok`, `bad`,
  `missing`, plus the distribution metadata assertion.

This closes the gap exposed after v1.0.1: the first `.gitattributes` protected
checkout bytes but was itself outside the payload manifest. It now has its
own manifest-listed pin and executable assertion without changing the
approved v1.0.0/v1.0.1 payload.

## Release history of the transport

- `v1.0.0-c_io2-shell` (prerelease, superseded): correct LF Git blobs and
  manifest, but no `.gitattributes`. First R8 standard Windows clone reported
  `ok=39 bad=145`. The failed audit/log is preserved; the release was not
  deleted or rewritten.
- `v1.0.1-c_io2-shell`: adds only `.gitattributes` (`* -text`). Package
  manifest SHA-256 `309DF116EDC69F72442246BE150C361BF0903728DB4F45EFE8295F6B8AD6F992`
  is identical to v1.0.0; all184 listed files are byte-identical. R8 from a
  standard clone of the published patch tag passed.
- Package v1.0.2: docs/version truth + protected distribution metadata; the
  RTL content version remains `1.0.0`. See `RELEASE_NOTES.md` and
  `RELEASE_STATUS.md`.
