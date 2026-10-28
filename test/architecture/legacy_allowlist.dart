/// Imports that already broke the layer rules when the boundary test landed.
///
/// Every row is debt: remove it as soon as the import is fixed. The test fails
/// on a new violation and on a row that no longer matches anything (`STALE`),
/// so this map can only shrink. Task 18 deletes it.
const Map<String, Set<String>> kLegacyViolations = <String, Set<String>>{};
