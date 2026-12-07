# Archive Ingest Manifest

Compare what was promised with what was delivered without uploading either archive. Hash a reference directory before handover and the received directory after extraction. The report distinguishes overwritten files, missing items, extras, unique byte-for-byte matches at new paths, and duplicates that make a rename ambiguous.

## Run

Requires Perl 5 with its core modules on a Unix-like system that provides `O_NOFOLLOW`. No dependencies to install. Use UTF-8 filenames and keep the output outside each scanned directory.

```sh
perl archive-ingest-manifest.pl snapshot reference/ > reference.json
perl archive-ingest-manifest.pl snapshot received/ > received.json
perl archive-ingest-manifest.pl compare reference.json received.json > report.json
```

`compare` exits 0 for an identical inventory, 1 for any difference (including moves), or 2 for invalid input or an I/O error. Only regular files are hashed; symlinks, special files, directory metadata and permissions are excluded. A move means the old path disappeared, the new path did not exist before, and that digest occurs at exactly one path in each inventory. It establishes byte equivalence, not the history of how the newer path was created. A path that still exists with different bytes is reported as changed, even when its old contents reappear elsewhere.

Snapshot a stable directory, not a tree being edited by other processes. The manifest is not a signature: obtain the reference manifest through a trusted channel. Both manifests contain relative filenames and hashes; keep them private if the filenames are sensitive.

## Demo and tests

```sh
sh demo/run.sh
prove -v test
```

The demo models a print handoff with a renamed cover proof, modified instructions, a missing credit file, and an additional color sample. Tests also cover duplicates shared with unchanged paths, non-ASCII names, links, FIFOs, and invalid input.
