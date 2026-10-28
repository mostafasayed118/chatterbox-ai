/// Imports that already broke the layer rules when the boundary test landed.
///
/// Every row is debt: remove it as soon as the import is fixed. The test fails
/// on a new violation and on a row that no longer matches anything (`STALE`),
/// so a wave may add an exact row when clearing it would change behavior or
/// require another task's file, and the row names the task that deletes it.
/// Task 13 cleared the last recovery rows and Task 18 deletes the map.
const Map<String, Set<String>> kLegacyViolations = <String, Set<String>>{};
