# Rename-Files — Modular Batch File Renaming Tool

A versatile PowerShell 7+ batch file renaming tool built with reusable modules.

## Quick Start

```powershell
# Preview what would change (always start with -DryRun)
./Rename-Files.ps1 -container "(*)" -arithmetic "-1" -rmver -filetype pdf -DryRun

# Execute renames
./Rename-Files.ps1 -container "(*)" -arithmetic "-1" -rmver -filetype pdf

# Undo last operation
./Rename-Files.ps1 -Undo
```

## Flags Reference

### File Selection

| Flag           | Description                          | Example              |
| -------------- | ------------------------------------ | -------------------- |
| -filetype      | Extension to target (default: pdf)   | -filetype docx       |
| -Recurse       | Include subdirectories               | -Recurse             |
| -regex         | Filter files by regex (wrap in <<>>) | -regex '<<^Report>>' |
| -CaseSensitive | Case-sensitive matching              | -CaseSensitive       |

### Numeric Identifier (Container)

| Flag             | Description                                       | Example                         |
| ---------------- | ------------------------------------------------- | ------------------------------- |
| -container       | Pattern with * (any digits) or ? (one digit each) | "(*)", "[*]", "-??-"            |
| -approx_position | Character range to search for container           | "1-5"                           |
| -range_start     | Process only files with identifier >= N           | -range_start 5                  |
| -range_end       | Process only files with identifier <= N           | -range_end 123                  |
| -arithmetic      | Operation on the number                           | "+1", "-2", "*2", "12", "", "0" |

**Arithmetic special values:**
- `""` (empty) — removes the number entirely: `(23) file.pdf` → `() file.pdf`
- `"0"` — replaces with zeros preserving width: `(58) file.pdf` → `(00) file.pdf`

### String Removal

| Flag      | Description                                 | Example             |
| --------- | ------------------------------------------- | ------------------- |
| -rmprefix | Remove literal prefix                       | -rmprefix "meta - " |
| -rmsuffix | Remove literal suffix before extension      | -rmsuffix " v1.0"   |
| -rmver    | Strip version suffixes (V1.0, _v2, -v1.0.1) | -rmver              |

### Sequence Insertion (`-addseq`)

Format: `"position,(container),start,end,padding,extra_zeros"`

```powershell
# Insert (003)..(012) at character 8, zero-padded with 2 extra zeros
-addseq "8,(x),3,12,true,2"   # produces (00003)..(00012)
```

| Column | Meaning                              | Default   |
| ------ | ------------------------------------ | --------- |
| 1      | Character position (1-based)         | required  |
| 2      | Container with x placeholder         | required  |
| 3      | Start number                         | required  |
| 4      | End number (blank = until last file) | unlimited |
| 5      | Pad to equal width                   | true      |
| 6      | Additional leading zeros             | 0         |

### Regex Find/Replace

```powershell
-regexfindwhat '<<\s+>>' -regexreplacewith '<<_>>'
```

Always wrap patterns in `<<>>` and use **single quotes** in PowerShell to avoid variable expansion.

### Trim Operations

| Flag             | Description                                             |
| ---------------- | ------------------------------------------------------- |
| -trim            | Remove leading & trailing spaces                        |
| -ltrim           | Remove leading spaces                                   |
| -rtrim           | Remove trailing spaces                                  |
| -atrim           | Remove ALL spaces                                       |
| -btrim           | Remove interior spaces only (preserve leading/trailing) |
| -replacetrim "-" | Replace all spaces with the given character             |

### Operational

| Flag     | Description                              |
| -------- | ---------------------------------------- |
| -DryRun  | Preview without renaming                 |
| -LogFile | Log file path (default: rename_log.json) |
| -Undo    | Reverse last rename session from log     |

## Execution Order

1. **Filter** files by `-filetype`, `-regex`, `-range_start`/`-range_end`
2. **Sort** by numeric identifier (or alphabetically)
3. **Remove prefix** (`-rmprefix`) — position offset tracked
4. **Remove suffix** (`-rmsuffix`)
5. **Strip version** (`-rmver`)
6. **Arithmetic** on container number (adjusted for prefix removal)
7. **Insert sequence** (`-addseq`, adjusted for prefix removal)
8. **Regex replace** (`-regexfindwhat`/`-regexreplacewith`)
9. **Trim** operations
10. **Rename** (with collision check) and **log**

## Module Architecture

```
Rename-Files/
├── Rename-Files.ps1                 # Main orchestrator
├── README.md
└── Modules/
    ├── FileFilterModule.psm1        # File discovery & regex filtering
    ├── ContainerModule.psm1         # Number extraction, range, sort, arithmetic
    ├── PrefixSuffixModule.psm1      # Prefix, suffix, version removal
    ├── StringTrimModule.psm1        # All trim variants
    ├── SequenceModule.psm1          # Numbered sequence insertion
    ├── RegexModule.psm1             # Regex find/replace with <<>> delimiters
    └── LogUndoModule.psm1           # JSON logging & undo
```

Each module exports reusable functions that can be imported independently for other tools.

## Examples

```powershell
# Original example: decrement (18)→(17), strip " V1.0"
./Rename-Files.ps1 -container "(*)" -arithmetic "-1" -range_start 17 -rmver -DryRun

# Remove prefix and suffix from Word docs
./Rename-Files.ps1 -rmprefix "DRAFT - " -rmsuffix " (copy)" -filetype docx -DryRun

# Zero-fill all identifiers in square brackets
./Rename-Files.ps1 -container "[*]" -arithmetic "0" -filetype txt -DryRun

# Replace spaces with hyphens in all CSVs recursively
./Rename-Files.ps1 -filetype csv -replacetrim "-" -Recurse -DryRun

# Regex: remove double spaces, then trim
./Rename-Files.ps1 -regexfindwhat '<<\s{2,}>>' -regexreplacewith '<< >>' -trim -DryRun

# Add sequence to files matching a pattern
./Rename-Files.ps1 -regex '<<^Report>>' -addseq "1,(x) - ,1,,true,0" -filetype pdf -DryRun
```

## Notes

- **Always use `-DryRun` first** to preview changes.
- **`-Undo`** reverses the last session only. Run multiple times for earlier sessions.
- **Regex on CLI**: use single quotes `'<<pattern>>'` to prevent PowerShell from expanding `$` and other special characters.
- **Collision safety**: if a rename would overwrite an existing file, that file is skipped with a warning.
- **Negative arithmetic**: if the result would be < 0, the file is skipped with a warning.
- Targets PowerShell 7+ but avoids PS7-only syntax for best-effort PS5.1 compatibility.


## Author

(c) 2025 @drgfragkos