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
make
sh tools/z_native.sh run.z -o run --json
./run
```

These commands assume a source checkout. With z installed, use
`z run.z -o run --json` instead. Library imports above refer to the
checkout's `stdlib` directory.

Check the JSON status and fix rejected proof obligations. Use `requires`
for function preconditions and `ensures` for postconditions. Freeing a
borrowed slice or aliasing a mutable slice argument is invalid.
The CLI returns `proven` on success, `rejected` for compiler diagnostics,
and `error` for assembly, linking or output failures. Check the exit status
as well as the JSON.

## Loop proofs

A loop that updates a count or sum often needs a bound on that variable.
State facts that hold before the first iteration and remain true after each
update. For a count, the number of matches cannot exceed the number of items
processed. This verified example demonstrates the pattern.

```z
@pure
def count_even(n: i64) -> i64:
    requires n >= 0 and n <= 1000
    i: i64 = 0
    count: i64 = 0
    while i < n:
        invariant 0 <= i and i <= n
        invariant 0 <= count and count <= i
        decreases n - i
        if i % 2 == 0:
            count = count + 1
        i = i + 1
    return count
```

For a running best, bound the best and current values by the number of items
processed where possible. For sums, bound each input and the accumulated sum
before arithmetic. Slice contents have no automatic range guarantee. Check
their ranges explicitly when needed. See [the runnable example](agent-invariants.z).
For up to 100000 values in [0, 1000], import `stdlib/slices.z` and call
`sum_checked_i64(values)`. It returns -1 if any value is outside that range.
For a window, use `sum_window_checked_i64(values, start, width)` with
0 <= start <= len(values) and 0 <= width <= 1000. It also returns -1 if
the window extends past the end of the slice.

For signed inputs in [-1000, 1000], `sum_signed_bounded_i64(values)` accepts
up to 100000 elements and returns 100000001 if an input is outside the range.
Its result contract bounds the value between -100000000 and 100000001.

For a maximum over fixed-width windows, use the checked helper so slice values
are validated before summation. This example prints the maximum and its first
starting index. Import the library from a root-level program.

```z
import "stdlib/slices.z"

def main() -> i64:
    values: mut slice[i64] = alloc_i64(12)
    for i in range(0, 12):
        values[i] = i % 5
    best: i64 = -1
    first: i64 = 0
    for start in range(0, 10):
        total: i64 = sum_window_checked_i64(values, start, 3)
        if total > best:
            best = total
            first = start
    print(best)
    print(first)
    free_slice(values)
    return 0
```

Range loops also support invariants. They are checked before the first
iteration and after each iteration, including `continue` paths. This example
tracks the count against the current index.

```z
@pure
def count_even_range(n: i64) -> i64:
    requires n >= 0 and n <= 1000
    count: i64 = 0
    for i in range(0, n):
        invariant 0 <= count and count <= i
        if i % 2 == 0:
            count = count + 1
    return count
```

Use `//` for integer division. For floating-point division, use `/` with
`f64` operands, converting integers with `to_f64` when needed.
Integer division and remainder truncate toward zero.

For sorted integer slices, `stdlib/sequence.z` provides
`lower_bound_i64(values, needle)`. It returns the first index with a value
at least as large as the needle, or the slice length if no such index exists.
The input must be sorted in ascending order and contain at most 1,000,000
elements.
