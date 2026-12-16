# Worked examples

C++-like pseudocode illustrating the non-obvious boundaries in `SKILL.md` (adapted from Logan Smith's *How to write the
perfect function*). Translate idioms to the target language.

## Dishonest accessors and hidden randomness

Hidden global state makes a query lie about its dependencies:

```cpp
vector<Asset> required_assets() {
    return all_assets() | filter([](const Asset& asset) {
        return !global_asset_manager().already_loaded(asset);
    });
}
```

Either rename it to expose the stateful lookup or pass the state explicitly:

```cpp
vector<Asset> unloaded_required_assets(
    span<const Asset> assets,
    const LoadedAssets& loaded
);
```

Same for randomness or clocks—inject them from the boundary so core logic is deterministic and testable:

```cpp
void ParticleWorld::populate(size_t count, Random& random);
```

## Separate core logic from I/O

Returning a full collection separates logic from printing, but can blow up memory:

```cpp
vector<string> all_permutations(string input); // factorial memory
```

A callback, iterator, generator, or stream preserves the honest boundary without materializing everything:

```cpp
void for_each_permutation(string input, auto visit) {
    sort(input.begin(), input.end());
    do {
        visit(input);
    } while (next_permutation(input.begin(), input.end()));
}
```

## Readable wide calls and weakest capability

Replace opaque boolean/primitive lists with a parameter object when order or meaning is ambiguous:

```cpp
// Unclear: set_timer(nullptr, "refresh", 5, true, false, true);
set_timer(SetTimerParams{
    .id = "refresh",
    .interval = 5s,
    .delay = true,
    .loop = false,
    .retriggerable = true,
});
```

Ask for the card, not the wallet—accept only the values and container capabilities the body actually needs:

```cpp
// Prefer specific inputs over a whole mutable Session:
Receipt purchase(AccountId account, Locale locale, Cart cart);

// Prefer a view/iterable over vector<int> unless contiguity or ownership is required:
int sum(span<const int> values);
```

## State-bound proof objects

A comment cannot enforce a lock precondition, and a generic `scoped_lock<Mutex>` only proves *some* mutex of that type
is locked. Bind the proof to the exact protected state:

```cpp
// Weak: Result update_shared_state(const scoped_lock<Mutex>& lock);

// Strong: only state.lock() can mint the guard accepted by state.update(...)
auto guard = state.lock();
state.update(guard);
```

## Invariants preserved after construction

Expose preconditions in types when they prevent likely or costly bugs:

```cpp
Vec3 bounce(Vec3 velocity, UnitVec3 normal);
```

Construct `UnitVec3` through checked normalization and expose only invariant-preserving operations. Avoid publicly
inheriting a mutable `Vec3`, which lets callers silently break unit length after construction. Skip wrapper types when
they add ceremony without preventing real mistakes.

## One level of abstraction and thin hooks

Do not mix business rules with normalization and a handwritten binary search:

```cpp
bool AssetManager::is_asset_of_type(string name, AssetType type) const {
    lowercase_ascii_in_place(name);
    // handwritten binary search over assets
    // compare found asset's type
}
```

Push lookup policy into an owning type or standard algorithm so the function stays at one conceptual level:

```cpp
bool AssetManager::is_asset_of_type(string_view name, AssetType type) const {
    const Asset* asset = assets_by_name.find(name);
    return asset && asset->type == type;
}
```

Keep framework hooks (`main`, frame callbacks, event handlers) as thin adapters into ordinary code:

```cpp
void FrameworkApp::update(Frame frame) {
    simulation.step(frame.delta());
    renderer.draw(simulation.snapshot());
}
```
