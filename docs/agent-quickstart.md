# Writing native z programs

Use Python-like indentation with spaces. Annotate parameters, return types and
local variables. The entry point is `def main() -> i64:` and returns 0 on
success. Print one value per `print` call.

Allocate integer slices with `alloc_i64(length)` and declare them as
`mut slice[i64]`. Free each owned slice with `free_slice` on every return
path. Fixed-size array literals such as `[0; 10]` are unsupported.

```z
def main() -> i64:
    values: mut slice[i64] = alloc_i64(4)
    for i in range(0, len(values)):
        values[i] = i * 2
    print(values[3])
    free_slice(values)
    return 0
```

Use `for i in range(0, n)` for bounded loops. When a slice index comes from
a calculation, check its bounds before indexing. When reading a slice value
for arithmetic, guard its range first. `stdlib/histogram.z` provides
`increment_bin_i64(counts, value, limit)` and `largest_bin_i64(counts)`.
Import a library with `import "stdlib/histogram.z"` from a root-level file.
Check the boolean result of a checked increment.

For frequency tasks, allocate one bin per possible value, update it once per
input, then scan the bins for the largest count. The [verified example](agent-histogram.z)
shows ownership cleanup and the checked library calls. This takes linear time
in the number of inputs and bins.

Compile and run with

```sh
sh tools/z_native.sh run.z -o run --json
./run
```

Check the JSON status and fix rejected proof obligations. Use `requires`
for function preconditions and `ensures` for postconditions. Freeing a
borrowed slice or aliasing a mutable slice argument is invalid.
