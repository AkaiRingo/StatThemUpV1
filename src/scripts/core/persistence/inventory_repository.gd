class_name InventoryRepository
extends RefCounted

## SQLite persistence repository for Inventory, Wallet Aurum, and ItemStack rows.

const PLAYER_INVENTORY_ID: String = "player_inventory"


static func save_inventory(db: DatabaseService, inventory: Inventory) -> bool:
	if db == null or not db.is_open() or inventory == null:
		return false

	var inv_id: String = inventory.id if not inventory.id.is_empty() else PLAYER_INVENTORY_ID
	var aurum: int = inventory.wallet.aurum if inventory.wallet != null else 0
	var now_utc: int = int(Time.get_unix_time_from_system())

	if not db.begin_transaction():
		return false

	var upsert_inv_sql: String = (
		"INSERT INTO inventories (id, size, aurum, updated_at_utc) VALUES (?, ?, ?, ?) "
		+ "ON CONFLICT(id) DO UPDATE SET "
		+ "size = excluded.size, "
		+ "aurum = excluded.aurum, "
		+ "updated_at_utc = excluded.updated_at_utc;"
	)
	if not db.execute(upsert_inv_sql, [inv_id, inventory.base_size, aurum, now_utc]):
		db.rollback()
		return false

	if not db.execute("DELETE FROM inventory_stacks WHERE inventory_id = ?;", [inv_id]):
		db.rollback()
		return false

	var has_is_new_col: bool = db.get_schema_version() >= 16
	var insert_stack_sql: String = (
		"INSERT INTO inventory_stacks "
		+ "(id, inventory_id, slot_index, item_id, definition_id, rarity_type, quantity, is_equipment, equipment_stats_json, is_new) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);"
	) if has_is_new_col else (
		"INSERT INTO inventory_stacks "
		+ "(id, inventory_id, slot_index, item_id, definition_id, rarity_type, quantity, is_equipment, equipment_stats_json) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?);"
	)

	for slot_idx: int in range(inventory.stacks.size()):
		var stack: ItemStack = inventory.stacks[slot_idx]
		if stack == null or stack.item == null or stack.item.definition == null:
			continue

		var stack_id: String = stack.id if not stack.id.is_empty() else GameConfig.generate_id()
		var item_obj: Item = stack.item
		var rarity_val: int = int(item_obj.rarity.rarity_type) if item_obj.rarity != null else int(ItemEnums.RarityType.COMMON)
		var is_eq: int = 1 if item_obj is Equipment else 0
		var stats_json: String = _serialize_equipment_stats(item_obj as Equipment) if item_obj is Equipment else "{}"
		var params: Array = [
			stack_id,
			inv_id,
			slot_idx,
			item_obj.id,
			item_obj.definition.id,
			rarity_val,
			stack.quantity,
			is_eq,
			stats_json,
		]
		if has_is_new_col:
			params.append(1 if stack.is_new else 0)

		var ok: bool = db.execute(insert_stack_sql, params)
		if not ok:
			db.rollback()
			return false

	if not db.commit():
		db.rollback()
		return false

	return true


static func load_inventory(
	db: DatabaseService,
	registry: ItemRegistry,
	inventory_id: String = PLAYER_INVENTORY_ID
) -> Inventory:
	if db == null or not db.is_open() or registry == null:
		return null

	var inv_row: Dictionary = db.fetch_one(
		"SELECT id, size, aurum FROM inventories WHERE id = ? LIMIT 1;",
		[inventory_id]
	)
	if inv_row.is_empty():
		return null

	var inv_size: int = int(inv_row.get("size", GameConfig.INVENTORY_DEFAULT_SIZE))
	var aurum: int = int(inv_row.get("aurum", 0))

	var has_is_new_col: bool = db.get_schema_version() >= 16
	var select_stack_sql: String = (
		"SELECT id, item_id, definition_id, rarity_type, quantity, is_equipment, equipment_stats_json, is_new "
		+ "FROM inventory_stacks WHERE inventory_id = ? ORDER BY slot_index ASC;"
	) if has_is_new_col else (
		"SELECT id, item_id, definition_id, rarity_type, quantity, is_equipment, equipment_stats_json "
		+ "FROM inventory_stacks WHERE inventory_id = ? ORDER BY slot_index ASC;"
	)
	var stack_rows: Array[Dictionary] = db.fetch_all(select_stack_sql, [inventory_id])

	var loaded_stacks: Array[ItemStack] = []
	for row: Dictionary in stack_rows:
		var stack_id: String = str(row.get("id", ""))
		var item_id: String = str(row.get("item_id", ""))
		var def_id: String = str(row.get("definition_id", ""))
		var r_type: ItemEnums.RarityType = int(row.get("rarity_type", int(ItemEnums.RarityType.COMMON))) as ItemEnums.RarityType
		var qty: int = maxi(1, int(row.get("quantity", 1)))
		var stats_json: String = str(row.get("equipment_stats_json", "{}"))
		var eq_stats: Dictionary = _parse_equipment_stats_json(stats_json)
		var is_new_flag: bool = (int(row.get("is_new", 0)) != 0) if has_is_new_col else false

		var item_obj: Item = registry.create_item_from_record(item_id, def_id, r_type, eq_stats)
		if item_obj == null:
			continue

		var stack: ItemStack = EquipmentStack.new(item_obj as Equipment, stack_id, is_new_flag) if item_obj is Equipment else ItemStack.new(item_obj, qty, stack_id, is_new_flag)
		loaded_stacks.append(stack)

	return Inventory.new(inv_size, Wallet.new(aurum), loaded_stacks, inventory_id)


static func has_inventory(
	db: DatabaseService,
	inventory_id: String = PLAYER_INVENTORY_ID
) -> bool:
	if db == null or not db.is_open():
		return false
	var row: Dictionary = db.fetch_one(
		"SELECT 1 AS present FROM inventories WHERE id = ? LIMIT 1;",
		[inventory_id]
	)
	return not row.is_empty()


static func delete_inventory(
	db: DatabaseService,
	inventory_id: String = PLAYER_INVENTORY_ID
) -> bool:
	if db == null or not db.is_open():
		return false
	if not db.begin_transaction():
		return false
	if not db.execute("DELETE FROM inventory_stacks WHERE inventory_id = ?;", [inventory_id]):
		db.rollback()
		return false
	if not db.execute("DELETE FROM inventories WHERE id = ?;", [inventory_id]):
		db.rollback()
		return false
	if not db.commit():
		db.rollback()
		return false
	return true


static func _serialize_equipment_stats(eq: Equipment) -> String:
	var out: Dictionary = {}
	if eq != null and eq.stats != null:
		for stat_obj: Stat in eq.stats.get_all_stats():
			if stat_obj != null and stat_obj.get_value() > 0:
				out[str(int(stat_obj.type))] = stat_obj.get_value()
	if eq != null and eq.has_stat_rolls():
		var rolls_out: Dictionary = {}
		var rolls: Dictionary = eq.get_stat_roll_offsets()
		for raw_k: Variant in rolls.keys():
			var offset: int = int(rolls[raw_k])
			if offset != 0:
				rolls_out[str(int(raw_k))] = offset
		if not rolls_out.is_empty():
			out["_rolls"] = rolls_out
	return JSON.stringify(out)


static func _parse_equipment_stats_json(raw_json: String) -> Dictionary:
	if raw_json.strip_edges().is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(raw_json)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}
