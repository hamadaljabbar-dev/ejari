type Item = { path: string; queued_at: string };
type Store = {
  inUse(path: string): Promise<boolean>;
  remove(path: string): Promise<void>;
  finish(item: Item, retry: boolean): Promise<void>;
};
const valid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/[A-Za-z0-9._-]{3,120}$/;

export async function drain(items: Item[], store: Store) {
  let removed = 0, retained = 0, failed = 0;
  for (const item of items) {
    try {
      if (!valid.test(item.path)) throw new Error("invalid_path");
      if (await store.inUse(item.path)) {
        // The last reference will enqueue a fresh item when deleted.
        retained++;
      } else {
        await store.remove(item.path);
        removed++;
      }
      await store.finish(item, false);
    } catch {
      failed++;
      await store.finish(item, true);
    }
  }
  return { removed, retained, failed };
}
