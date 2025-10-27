@tool
extends Control

# TODO
# animation tracks clamp
# curves

# DATA STRUCTURE
# bones = {
# 	<name> = {
# 		model: {},
# 		bone: Node2D
#		}
# }
#
# slots = {
# 	<name> = {
# 		slot: Sprite2D,
# 		parent: String,
# 		z: int
# 	}
# }
#
# atlas_regions = {
# 	<slot_name>: Rect2
# }
#
# skins = [
# 	{
# 		slots = {
# 			<name> = {
# 				slot: Sprite2D,
# 				parent: String = <bone name>,
# 				display_index: int,
# 				z: int,
# 				displays = [
# 					{
# 						name: String
#						path: String,
# 						pos: Vector2,
# 						scl: Vector2,
# 						rot: int,
# 						region: Rect2,
# 						texture
# 					}
# 				]
# 			}
# 		}
# 	}
# ]

@onready var modelpicker = %Main/Properties/Properties/Model
@onready var atlaspicker = %Main/Properties/Properties/Atlas

func _import_pressed() -> void:
	if modelpicker.edited_resource:
		import(modelpicker.edited_resource, atlaspicker.edited_resource)

func import(model_res: Resource, atlas: Resource = null) -> void:
	var model_path = model_res.resource_path
	var model = model_res.data

	var arms = {}
	for arm in model.armature:
		var imported = import_armature(arm, atlas, model_path)
		if imported:
			arms[arm.name] = imported

# -- pack scenes ----
	for arm in arms:
		var scene = PackedScene.new()
		var result = scene.pack(arms[arm])
		if result == OK:
			var error = ResourceSaver.save(scene, model_path.get_base_dir() + "/" + arm + ".tscn")
			if error != OK:
				push_error(error)
			else:
				print(model_path + " | " + arm + " successfully imported")

func import_armature(arm, atlas, model_path):
	if arm.type != "Armature":
		return
	var atlas_path
	var atlas_regions = {}
	if atlas:
		atlas = atlas.data
		atlas_path = model_path.get_base_dir()+"/"+atlas.imagePath
		for slot in atlas.SubTexture:
			atlas_regions[slot.name] = Rect2(slot.x, slot.y, slot.width, slot.height)
	var bones = {}
	var bones_list = []
	var slots = {}
	var skins = []

	var root = Node2D.new()
	root.name = arm.name
	var skel = Skeleton2D.new()
	skel.name = "Skeleton2D"
	root.add_child(skel)
	skel.owner = root
	var poly = Node2D.new()
	poly.name = "Polygons"
	root.add_child(poly)
	poly.owner = root

# -- import ik ------
	var ik = {}
	if arm.has("ik"):
		for i in arm.ik:
			ik[i.target] = i

# -- import bones ------
	bones[arm.bone[0].name] = {src=arm.bone[0],node=skel}
	bones_list.append(bones[arm.bone[0].name])
	for i in range(1, len(arm.bone)):
		var arm_bone = arm.bone[i]
		var bone = {src = arm_bone}
		if arm_bone.has("transform"):
			bone.pos = Vector2(arm_bone.transform.x if arm_bone.transform.has("x") else 0, arm_bone.transform.y if arm_bone.transform.has("y") else 0)
			bone.rot = arm_bone.transform.skX if arm_bone.transform.has("skX") else 0
		bone.len = arm_bone.length
		bones[arm_bone.name] = bone
		bones_list.append(bones[arm_bone.name])

# -- import slots ------
	for i in range(len(arm.slot)):
		var slot = arm.slot[i]
		slots[slot.name] = {display_index = slot.displayIndex if slot.has("displayIndex") else 0,
							parent = slot.parent, z = i}

# -- import skins ------
	for arm_skin in arm.skin:
		var skin = {slots={}}
		for arm_slot in arm_skin.slot:
			var slot = slots[arm_slot.name]
			slot.displays = []
			for arm_disp in arm_slot.display:
				var type = arm_disp.type if arm_disp.has("type") else "image"
				var disp = {name = arm_disp.name, type = type,
					path = arm_disp.path if arm_disp.has("path") else arm_disp.name,
					pos = Vector2(),
					scl = Vector2.ONE,
					rot = 0
				}
				if arm_disp.has("transform"):
					disp.pos = Vector2(arm_disp.transform.x if arm_disp.transform.has("x") else 0,
						arm_disp.transform.y if arm_disp.transform.has("y") else 0)
					disp.scl = Vector2(arm_disp.transform.scX if arm_disp.transform.has("scX") else 1,
						arm_disp.transform.scY if arm_disp.transform.has("scY") else 1)
					disp.rot = deg_to_rad(arm_disp.transform.skX) if arm_disp.transform.has("skX") else 0
				disp.size = Vector2()
				if arm_disp.has("width"):
					disp.size.x = arm_disp.width
				if arm_disp.has("height"):
					disp.size.y = arm_disp.height
				if atlas:
					disp.texture = load(atlas_path)
					disp.region = atlas_regions[arm_disp.name]
				else:
					disp.texture = load(model_path.substr(0, model_path.rfind("_"))+"_texture/"+disp.path+".png")
				if type == "mesh":
					disp.poly = PackedVector2Array()
					disp.uv = PackedVector2Array()
					disp.tris = Array()

				# raw vertices
					var rawverts = []
					var verts = []
					for i in range(len(arm_disp.vertices)/2):
						rawverts.append({i=i,v=Vector2(arm_disp.vertices[i*2],arm_disp.vertices[i*2+1])})

				# raw uvs
					var rawuvs = []
					var uvs = []
					for i in range(len(arm_disp.uvs)/2):
						rawuvs.append(Vector2(arm_disp.uvs[i*2],arm_disp.uvs[i*2+1]))

				# raw edges
					var rawedges = []
					var edges = []
					for i in range(len(arm_disp.edges)/2):
						rawedges.append(Vector2(arm_disp.edges[i*2],arm_disp.edges[i*2+1]))
					# for i in range(len(arm_disp.userEdges)/2):
					# 	rawedges.append(Vector2(arm_disp.userEdges[i*2],arm_disp.userEdges[i*2+1]))

				# raw tris
					var rawtris = []
					var tris = []
					for i in range(len(arm_disp.triangles)/3):
						rawtris.append([int(arm_disp.triangles[i*3]),int(arm_disp.triangles[i*3+1]),int(arm_disp.triangles[i*3+2])])

				# raw weights
					var rawws = arm_disp.weights
					var ws = {}

				# process edges & verts
					edges.append(rawedges.pop_front())
					while len(rawedges)>0:
						for i in range(len(rawedges)):
							if rawedges[i].x == edges[-1].y:
								edges.append(rawedges.pop_at(i))
								break
					for e in edges:
						verts.append(rawverts[e.x])
					disp.intver = len(rawverts) - len(verts)
					for v in rawverts:
						if !(v in verts):
							verts.append(v)

				# maps
					var map_fr_raw = {}
					var map_to_raw = {}
					for i in range(len(verts)):
						map_fr_raw[verts[i].i] = i
						map_to_raw[i] = verts[i].i

				# process uvs
					for i in range(len(rawuvs)):
						uvs.append(rawuvs[map_to_raw[i]]*disp.size-disp.size/2)

				# process tris
					for tri in rawtris:
						tris.append(PackedInt32Array([
							map_fr_raw[tri[0]],
							map_fr_raw[tri[1]],
							map_fr_raw[tri[2]]]))

				# process weights
					var v_c = 0
					while len(rawws)>0:
						var len = rawws.pop_front()
						var v = {}
						for i in range(len):
							var bone = bones_list[rawws.pop_front()].src.name
							if !ws.has(bone):
								ws[bone] = {}
							ws[bone][v_c] = rawws.pop_front()
						v_c += 1
					rawws = ws
					ws = {}

					for bone in rawws:
						ws[bone] = PackedFloat32Array()
						for ri in map_fr_raw:
							var i = map_fr_raw[ri]
							ws[bone].append(rawws[bone][ri] if rawws[bone].has(ri) else 0)

				# final import
					for v in verts:
						disp.poly.append(v.v)
					disp.uv.append_array(uvs)
					disp.tris = tris
					disp.ws = ws

				slot.displays.append(disp)
			skin.slots[arm_slot.name] = slot
		skins.append(skin)

# -- create nodes ------
	# bones bones bones
	for bone_name in bones:
		if bone_name == arm.bone[0].name:
			continue
		var bone = bones[bone_name]
		var node
		if bone_name in ik:
			node = Marker2D.new()
			node.gizmo_extents = 50
			ik[bone_name].node = node
		else:
			node = Bone2D.new()
			node.auto_calculate_length_and_angle = false
			node.position = bone.pos
			node.rotation_degrees = bone.rot
			node.set_length(bone.len)
			node.set_bone_angle(0)
			node.set_rest(node.transform)
		node.name = bone.src.name
		bone.node = node
		bones[bones[bone_name].src.parent].node.add_child(node)
		node.owner = root

	# slots
	for slot_name in skins[0].slots:
		var slot = skins[0].slots[slot_name]
		for disp in slot.displays:
			if disp.type == "mesh" and !slot.has("mesh"):
				var mesh = Polygon2D.new()
				slot.mesh = mesh
				poly.add_child(mesh)
				mesh.owner = root
				mesh.name = slot_name
				mesh.z_index = slot.z
				mesh.z_as_relative = false
			elif disp.type == "image" and !slot.has("sprite"):
				var img = Sprite2D.new()
				slot.sprite = img
				bones[slot.parent].node.add_child(img)
				img.owner = root
				img.name = slot_name
				img.z_index = slot.z
				img.z_as_relative = false
		if slot.has("sprite"):
			var img = slot.sprite
			if atlas:
				img.texture = slot.displays[0].texture
				img.region_enabled = true
			if slot.display_index >= 0:
				var disp = slot.displays[slot.display_index]
				img.position = disp.pos
				img.scale = disp.scl
				img.rotation = disp.rot
				if atlas:
					img.region_rect = atlas_regions[disp.name]
				else:
					img.texture = disp.texture
		if slot.has("mesh"):
			var mesh = slot.mesh
			mesh.skeleton = NodePath("../../"+skel.name)
			if slot.display_index >= 0:
				var disp = slot.displays[slot.display_index]
				mesh.position = disp.pos
				mesh.scale = disp.scl
				mesh.rotation = disp.rot
				mesh.texture = disp.texture
				mesh.texture_offset = disp.texture.get_size()/2
				mesh.polygon = disp.poly
				mesh.uv = disp.uv
				mesh.polygons = disp.tris
				mesh.internal_vertex_count = disp.intver
				for bone in disp.ws:
					# print(root.get_path_to(bones[bone].bone,true))
					mesh.add_bone(skel.get_path_to(bones[bone].node,true), disp.ws[bone])

# -- misc ------

# -- setup IK ------
	if len(ik)>0:
		var modstack = SkeletonModificationStack2D.new()
		modstack.enabled = true
		skel.set_modification_stack(modstack)
		for i in ik:
			var mod = SkeletonModification2DFABRIK.new()
			mod.target_nodepath = skel.get_path_to(bones[i].node)
			mod.fabrik_data_chain_length = ik[i].chain + 1
			var bone = bones[ik[i].bone].node
			for c in range(ik[i].chain + 1):
				mod.set_fabrik_joint_bone2d_node(ik[i].chain - c, skel.get_path_to(bone))
				# mod.set_fabrik_joint_bone_index(ik[i].chain - c, bone.get_index_in_skeleton())
				bone = bone.get_parent()
			modstack.add_modification(mod)
		

# -- animations ------
	if arm.has("animation"):
		var animpl = AnimationPlayer.new()
		var animlib = AnimationLibrary.new()
		animlib.add_animation("RESET", Animation.new())
		animpl.add_animation_library("", animlib)
		animpl.name = "AnimationPlayer"
		root.add_child(animpl)
		animpl.owner = root

		for arm_anim in arm.animation:
			# print(model_anim.name)
			var reset = animlib.get_animation("RESET")
			var anim = Animation.new()
			animlib.add_animation(arm_anim.name, anim)
			anim.set_length(arm_anim.duration / arm.frameRate)
			anim.set_step(1 / arm.frameRate)
			if arm_anim.playTimes == 0:
				anim.set_loop_mode(1)

# -- animations -- bones ------
			for arm_bone in (arm_anim.bone if arm_anim.has("bone") else []):
				var path = String(root.get_path_to(bones[arm_bone.name].node))
				# print("\t" + model_bone.name + ":\t" + path)

				if arm_bone.has("translateFrame"):
					var def_pos = bones[arm_bone.name].node.position
					var track = anim.add_track(0)
					anim.track_set_path(track, path+":position")
					if reset.find_track(path+":position", 0) < 0:
						var reset_track = reset.add_track(0)
						reset.track_set_path(reset_track, path+":position")
						reset.track_insert_key(reset_track,0,def_pos)
					var time = 0
					for frame in arm_bone.translateFrame:
						var new_pos = def_pos
						if frame.has("x"):
							new_pos.x += frame.x
						if frame.has("y"):
							new_pos.y += frame.y
						anim.track_insert_key(track,time/arm.frameRate,new_pos)
						time += frame.duration if frame.has("duration") else 1

				if arm_bone.has("rotateFrame"):
					var def_rot = bones[arm_bone.name].node.rotation
					var track = anim.add_track(0)
					anim.track_set_path(track, path+":rotation")
					if reset.find_track(path+":rotation", 0) < 0:
						var reset_track = reset.add_track(0)
						reset.track_set_path(reset_track, path+":rotation")
						reset.track_insert_key(reset_track,0,def_rot)
					var time = 0
					for frame in arm_bone.rotateFrame:
						var new_rot = def_rot
						if frame.has("rotate"):
							new_rot += deg_to_rad(frame.rotate)
						anim.track_insert_key(track,time/arm.frameRate,new_rot)
						time += frame.duration if frame.has("duration") else 1

				if arm_bone.has("scaleFrame"):
					var def_scl = bones[arm_bone.name].node.scale
					var track = anim.add_track(0)
					anim.track_set_path(track, path+":scale")
					if reset.find_track(path+":scale", 0) < 0:
						var reset_track = reset.add_track(0)
						reset.track_set_path(reset_track, path+":scale")
						reset.track_insert_key(reset_track,0,def_scl)
					var time = 0
					for frame in arm_bone.scaleFrame:
						var new_scl = Vector2(frame.x if frame.has("x") else 1,
																	frame.y if frame.has("y") else 1)
						anim.track_insert_key(track,time/arm.frameRate,new_scl)
						time += frame.duration if frame.has("duration") else 1


# -- return ------
	return root





func process_import(model_res: Resource, atlas_mode: bool = false, atlas_res: Resource = null) -> void:
	var model_path = model_res.resource_path
	var model = model_res.data
	var atlas
	var atlas_path
	if atlas_mode:
		atlas = atlas_res.data
		atlas_path = model_path.get_base_dir()+"/"+atlas.imagePath

# -- base nodes creation -------------------------------------------------------
	var model_arm = model.armature[0]
	var arm = Node2D.new()
	arm.name = model.name
	var model_root = model_arm.bone[0].name

	var bones = {}
	bones[model_root] = {bone=arm}
	var bones_list = []
	for bone_i in range(1, len(model_arm.bone)):
		var model_bone = model_arm.bone[bone_i]
		var bone = Node2D.new()
		bone.name = model_bone.name
		if model_bone.has("transform"):
			bone.position = Vector2(model_bone.transform.x if model_bone.transform.has("x") else 0, model_bone.transform.y if model_bone.transform.has("y") else 0)
			bone.rotation_degrees = model_bone.transform.skX if model_bone.transform.has("skX") else 0
		bones_list.append(model_bone.name)
		bones[model_bone.name] = {model = model_bone, bone = bone}
	
	for bone_name in bones_list:
		bones[bones[bone_name].model.parent].bone.add_child(bones[bone_name].bone)
		bones[bone_name].bone.owner = arm
	# bones bones bones

# -- import data structure -----------------------------------------------------
	var atlas_regions = {}
	if atlas_mode:
		for slot in atlas.SubTexture:
			atlas_regions[slot.name] = Rect2(slot.x, slot.y, slot.width, slot.height)
	var slots = {}
	for slot_i in range(len(model_arm.slot)):
		var slot = model_arm.slot[slot_i]
		slots[slot.name] = {display_index = slot.displayIndex if slot.has("displayIndex") else 0,
												parent = slot.parent, z = slot_i}

	var skins = []
	for model_skin in model_arm.skin:
		var skin = {}
		skin.slots = {}
		for model_slot in model_skin.slot:
			var slot = {}
			slot.parent = slots[model_slot.name].parent
			slot.display_index = slots[model_slot.name].display_index
			slot.z = slots[model_slot.name].z
			slot.displays = []
			for model_display in model_slot.display:
				var display = {name = model_display.name,
											path = model_display.path if model_display.has("path") else model_display.name,
											pos = Vector2(),
											scl = Vector2.ONE,
											rot = 0, region = Rect2(),
											texture = null}
				if model_display.has("transform"):
					display.pos = Vector2(model_display.transform.x if model_display.transform.has("x") else 0,
																model_display.transform.y if model_display.transform.has("y") else 0)
					display.scl = Vector2(model_display.transform.scX if model_display.transform.has("scX") else 1,
																model_display.transform.scY if model_display.transform.has("scY") else 1)
					display.rot = deg_to_rad(model_display.transform.skX) if model_display.transform.has("skX") else 0
				if atlas_mode:
					display.texture = load(atlas_path)
					display.region = atlas_regions[model_display.name]
				else:
					display.texture = load(model_path.substr(0, model_path.rfind("_"))+"_texture/"+display.path+".png")

				slot.displays.append(display)
				skin.slots[model_slot.name] = slot
		skins.append(skin)
	# Log.prn(skins)

	# make slots
	for slot_name in skins[0].slots:
		var model_slot = skins[0].slots[slot_name]
		var slot = Sprite2D.new()
		skins[0].slots[slot_name].slot = slot
		slot.name = slot_name
		bones[model_slot.parent].bone.add_child(slot)
		slot.owner = arm
		slot.z_as_relative = false
		slot.z_index = model_slot.z
		if atlas_mode:
			slot.texture = model_slot.displays[0].texture
			slot.region_enabled = true
		if model_slot.display_index >= 0:
			var display = model_slot.displays[model_slot.display_index]
			slot.position = display.pos
			slot.scale = display.scl
			slot.rotation = display.rot
			if atlas_mode:
				slot.region_rect = atlas_regions[display.name]
			else:
				slot.texture = display.texture


# -- animations ----------------------------------------------------------------
	var animplayer = AnimationPlayer.new()
	var animlib = AnimationLibrary.new()
	animlib.add_animation("RESET", Animation.new())
	animplayer.add_animation_library("", animlib)
	animplayer.name = "AnimationPlayer"
	arm.add_child(animplayer)
	animplayer.owner = arm

	for model_anim in model_arm.animation:
		# print(model_anim.name)
		var reset = animlib.get_animation("RESET")
		var anim = Animation.new()
		animlib.add_animation(model_anim.name, anim)
		anim.set_length(model_anim.duration / model_arm.frameRate)
		anim.set_step(1 / model_arm.frameRate)
		if model_anim.playTimes == 0:
			anim.set_loop_mode(1)

# -- animations -- bones -------------------------------------------------------
		for model_bone in (model_anim.bone if model_anim.has("bone") else []):
			var path = String(arm.get_path_to(bones[model_bone.name].bone))
			# print("\t" + model_bone.name + ":\t" + path)

			if model_bone.has("translateFrame"):
				var def_pos = bones[model_bone.name].bone.position
				var track = anim.add_track(0)
				anim.track_set_path(track, path+":position")
				if reset.find_track(path+":position", 0) < 0:
					var reset_track = reset.add_track(0)
					reset.track_set_path(reset_track, path+":position")
					reset.track_insert_key(reset_track,0,def_pos)
				var time = 0
				for frame in model_bone.translateFrame:
					var new_pos = def_pos
					if frame.has("x"):
						new_pos.x += frame.x
					if frame.has("y"):
						new_pos.y += frame.y
					anim.track_insert_key(track,time/model_arm.frameRate,new_pos)
					time += frame.duration if frame.has("duration") else 1

			if model_bone.has("rotateFrame"):
				var def_rot = bones[model_bone.name].bone.rotation
				var track = anim.add_track(0)
				anim.track_set_path(track, path+":rotation")
				if reset.find_track(path+":rotation", 0) < 0:
					var reset_track = reset.add_track(0)
					reset.track_set_path(reset_track, path+":rotation")
					reset.track_insert_key(reset_track,0,def_rot)
				var time = 0
				for frame in model_bone.rotateFrame:
					var new_rot = def_rot
					if frame.has("rotate"):
						new_rot += deg_to_rad(frame.rotate)
					anim.track_insert_key(track,time/model_arm.frameRate,new_rot)
					time += frame.duration if frame.has("duration") else 1

			if model_bone.has("scaleFrame"):
				var def_scl = bones[model_bone.name].bone.scale
				var track = anim.add_track(0)
				anim.track_set_path(track, path+":scale")
				if reset.find_track(path+":scale", 0) < 0:
					var reset_track = reset.add_track(0)
					reset.track_set_path(reset_track, path+":scale")
					reset.track_insert_key(reset_track,0,def_scl)
				var time = 0
				for frame in model_bone.scaleFrame:
					var new_scl = Vector2(frame.x if frame.has("x") else 1,
																frame.y if frame.has("y") else 1)
					anim.track_insert_key(track,time/model_arm.frameRate,new_scl)
					time += frame.duration if frame.has("duration") else 1

# -- animations -- slots -------------------------------------------------------
		for model_slot in (model_anim.slot if model_anim.has("slot") else []):
			var slot = skins[0].slots[model_slot.name]
			var path = String(arm.get_path_to(slot.slot))
			# print(model_slot.name+": "+path)
			if model_slot.has("displayFrame"):
				var pos_track = anim.add_track(0)
				anim.value_track_set_update_mode(pos_track,1)
				var scl_track = anim.add_track(0)
				anim.value_track_set_update_mode(scl_track,1)
				var rot_track = anim.add_track(0)
				anim.value_track_set_update_mode(rot_track,1)
				var reg_track
				var tex_track 
				if atlas_mode:
					reg_track = anim.add_track(0)
					anim.value_track_set_update_mode(reg_track,1)
				else:
					tex_track = anim.add_track(0)
					anim.value_track_set_update_mode(tex_track,1)

				if reset.find_track(path+":position", 0) < 0:
						var reset_track = reset.add_track(0)
						reset.track_set_path(reset_track, path+":position")
						reset.track_insert_key(reset_track,0,slot.slot.position)
				if reset.find_track(path+":rotation", 0) < 0:
						var reset_track = reset.add_track(0)
						reset.track_set_path(reset_track, path+":rotation")
						reset.track_insert_key(reset_track,0,slot.slot.rotation)
				if reset.find_track(path+":scale", 0) < 0:
						var reset_track = reset.add_track(0)
						reset.track_set_path(reset_track, path+":scale")
						reset.track_insert_key(reset_track,0,slot.slot.scale)
				if not atlas_mode:
					if reset.find_track(path+":texture", 0) < 0:
						var reset_track = reset.add_track(0)
						reset.track_set_path(reset_track, path+":texture")
						reset.track_insert_key(reset_track,0,slot.slot.texture)
				else:
					if reset.find_track(path+":region_rect", 0) < 0:
						var reset_track = reset.add_track(0)
						reset.track_set_path(reset_track, path+":region_rect")
						reset.track_insert_key(reset_track,0,slot.slot.region_rect)

				var time = 0
				for frame in model_slot.displayFrame:
					var dis_index = frame.value if frame.has("value") else 0
					var display = skins[0].slots[model_slot.name].displays[dis_index]
					anim.track_set_path(pos_track, path+":position")
					anim.track_insert_key(pos_track,time/model_arm.frameRate,display.pos if dis_index >= 0 else Vector2())
					anim.track_set_path(scl_track, path+":scale")
					anim.track_insert_key(scl_track,time/model_arm.frameRate,display.scl if dis_index >= 0 else Vector2(1,1))
					anim.track_set_path(rot_track, path+":rotation")
					anim.track_insert_key(rot_track,time/model_arm.frameRate,display.rot if dis_index >= 0 else 0)
					if atlas_mode:
						anim.track_set_path(reg_track, path+":region_rect")
						anim.track_insert_key(reg_track,time/model_arm.frameRate,display.region if dis_index >= 0 else Rect2())
					else:
						anim.track_set_path(tex_track, path+":texture")
						anim.track_insert_key(tex_track,time/model_arm.frameRate,display.texture if dis_index >= 0 else null)
					time += frame.duration if frame.has("duration") else 1

# -- pack scene ----------------------------------------------------------------
	var scene = PackedScene.new()
	var result = scene.pack(arm)
	if result == OK:
		var error = ResourceSaver.save(scene, model_path.get_basename()+".tscn")  # Or "user://..."
		if error != OK:
			push_error(error)
		else:
			print(model_path + " successfully imported")
