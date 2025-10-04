extends CharacterBody3D

# ========== MOVEMENT SETTINGS ==========
const WALK_SPEED = 5.0
const SPRINT_SPEED = 8.0
const RELOAD_SPEED = 6.5
const JUMP_VELOCITY = 4.5  # Back to original for consistent height
const SENSITIVITY = 0.003

# ========== ANIMATION SETTINGS ==========
const SHOOT_ANIM_SPEED = 2.5
const RELOAD_ANIM_SPEED = 1.4
const WALK_ANIM_SPEED = 1.0
const RUN_ANIM_SPEED = 1.5

# ========== ANIMATION NAMES (Easy to change!) ==========
# Gun Animations (if using gun-based animations)
const GUN_IDLE_ANIM = "Pistol_IDLE"
const GUN_WALK_ANIM = "Pistol_WALK"  
const GUN_RUN_ANIM = "Pistol_RUN"
const GUN_SHOOT_ANIM = "Pistol_FIRE"
const GUN_RELOAD_ANIM = "Pistol_RELOAD"

# Character Animations (if using Mixamo character animations)
const CHAR_IDLE_ANIM = "mixamo_com"
const CHAR_WALK_ANIM = "Walking"
const CHAR_RUN_ANIM = "Running"
const CHAR_SHOOT_ANIM = "Shooting"
const CHAR_RELOAD_ANIM = "Reloading"

# Animation Mode Setting - Change this to switch between gun and character animations
enum ANIMATION_MODE { GUN_ONLY, CHARACTER_ONLY, BOTH }
const CURRENT_ANIMATION_MODE = ANIMATION_MODE.GUN_ONLY  # Change this easily!

# ========== VISUAL SETTINGS ==========
const BASE_FOV = 75.0
const BOB_FREQ = 2.0
const BOB_AMP = 0.08

# ========== MINI CAMERA SETTINGS ==========
const MINI_CAM_DISTANCE = 3.0
const MINI_CAM_HEIGHT = 1.5
const MINI_CAM_FOV = 60.0

# ========== AMMO SETTINGS ==========
const MAX_AMMO = 30
const STARTING_AMMO = 30
const STARTING_RESERVE = 120
const RELOAD_TIME = 2.0

# ========== INTERNAL VARIABLES ==========
var speed = WALK_SPEED
var gravity = 9.8
var t_bob = 0.0

# Mini camera manual offset storage
var manual_camera_offset: Vector3
var manual_camera_rotation: Vector3

# States
var is_moving = false
var is_shooting = false
var is_reloading = false
var current_movement_anim = ""
var current_character_anim = ""

# Ammo system
var current_ammo = STARTING_AMMO
var max_ammo = MAX_AMMO
var reserve_ammo = STARTING_RESERVE
var reload_start_time = 0.0
var reload_progress = 0.0

# Scene references
var bullet = load("res://Scenes/bullet.tscn")
@onready var head = $Head
@onready var camera = $Head/Camera3D
@onready var gun_anim = $Head/Camera3D/Rifle/AnimationPlayer
@onready var gun_barrel = $Head/Camera3D/Rifle/RayCast3D
@onready var ammo_label = $Head/Camera3D/Label3D
@onready var reload_bar = $Head/Camera3D/ReloadBar3D

# Character model references (add these for Mixamo character)
@onready var character_model = $Model  # Add your Mixamo character here
@onready var character_anim = $Model/AnimationPlayer  # Character animation player

# Mini camera references - Fixed node path
@onready var mini_viewport_container = $CanvasLayer/MiniViewportContainer
@onready var mini_viewport = $CanvasLayer/MiniViewportContainer/MiniViewport
@onready var mini_camera = $CanvasLayer/MiniViewportContainer/MiniViewport/MiniCamera3D

func _ready():
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_update_ammo_display()
	_setup_mini_camera()
	
	# Set player and gun to be visible on layer 2 (for mini camera only)
	_set_node_visibility_layer(self, 2)  # Player body
	if head:
		_set_node_visibility_layer(head, 2)  # Head and all gun components
	
	# Store the manual camera offset and rotation from your editor positioning
	if mini_camera:
		manual_camera_offset = mini_camera.global_position - global_position
		manual_camera_rotation = mini_camera.rotation
		print("Manual camera offset stored: ", manual_camera_offset)
		print("Manual camera rotation stored: ", manual_camera_rotation)
	
	if reload_bar:
		reload_bar.visible = false

func _setup_mini_camera():
	# Check if all nodes exist before setup
	if not mini_camera or not mini_viewport or not mini_viewport_container:
		print("Mini camera nodes not found! Check your node structure.")
		return
	
	# Set up mini camera properties
	mini_camera.fov = MINI_CAM_FOV
	
	# Set mini camera to only see layer 2 (player layer)
	mini_camera.cull_mask = 2
	
	# Create environment with custom image background
	var custom_env = Environment.new()
	custom_env.background_mode = Environment.BG_SKY
	
	# Create sky with your custom image
	var sky = Sky.new()
	var sky_material = PanoramaSkyMaterial.new()
	
	# Load your custom background image (put your image in res://textures/ folder)
	sky_material.panorama = load("res://black-texture-glitch-effect-background.png")  # Change this path
	
	sky.sky_material = sky_material
	custom_env.sky = sky
	
	# Set up lighting
	custom_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	custom_env.ambient_light_color = Color.WHITE
	custom_env.ambient_light_energy = 1.2
	
	mini_camera.environment = custom_env
	
	# Ensure viewport is set up correctly
	mini_viewport.size = Vector2i(200, 150)
	mini_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	
	print("Mini camera setup complete!")
	print("Camera parent: ", mini_camera.get_parent().name)

# Helper function to set visibility layers for nodes (excludes UI elements)
func _set_node_visibility_layer(node: Node, layer: int):
	# Skip UI elements completely - keep them on default layer 1
	if node is Label3D or node.name.contains("Label") or node.name.contains("ReloadBar"):
		print("Skipping UI element: ", node.name)
		return
	
	# Set visibility layer for 3D visual nodes
	if node is VisualInstance3D:
		node.layers = layer
		print("Set layer ", layer, " for: ", node.name)
	elif node is MeshInstance3D:
		node.layers = layer
		print("Set layer ", layer, " for: ", node.name)
	
	# Recursively set for all children
	for child in node.get_children():
		_set_node_visibility_layer(child, layer)

func _unhandled_input(event):
	if event is InputEventMouseMotion:
		_handle_mouse_look(event)
	
	# Toggle mini camera with your custom key
	if Input.is_action_just_pressed("miniCamera"):
		_toggle_mini_camera()

func _toggle_mini_camera():
	if mini_viewport_container:
		mini_viewport_container.visible = !mini_viewport_container.visible
		print("Mini camera toggled: ", mini_viewport_container.visible)

func _physics_process(delta):
	_update_states(delta)
	_handle_physics(delta)
	_handle_shooting()
	_handle_reload_input()
	_update_mini_camera()
	move_and_slide()

func _update_mini_camera():
	if not mini_camera:
		return
	
	# Rotate the manual offset to follow player rotation
	var rotated_offset = manual_camera_offset.rotated(Vector3.UP, head.rotation.y)
	
	# Position camera with rotated offset
	mini_camera.global_position = global_position + rotated_offset
	
	# Rotate camera to maintain same viewing angle relative to player
	mini_camera.rotation = manual_camera_rotation + Vector3(0, head.rotation.y, 0)

# ========== MOUSE & CAMERA ==========
func _handle_mouse_look(event):
	head.rotate_y(-event.relative.x * SENSITIVITY)
	camera.rotate_x(-event.relative.y * SENSITIVITY)
	camera.rotation.x = clamp(camera.rotation.x, deg_to_rad(-40), deg_to_rad(60))

# ========== PHYSICS & MOVEMENT ==========
func _handle_physics(delta):
	# Gravity
	if not is_on_floor():
		velocity.y -= gravity * delta
	
	# Jump
	if Input.is_action_just_pressed("jump") and is_on_floor():
		velocity.y = JUMP_VELOCITY
	
	# Movement speed with smooth transitions
	var target_speed = _get_target_speed()
	speed = lerp(speed, target_speed, delta * 8.0)
	
	# Movement direction
	var input_dir = Input.get_vector("left", "right", "forward", "backward")
	var direction = (head.transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	
	# Apply movement
	_apply_movement(direction, delta)
	
	# Visual effects
	_update_fov(delta)
	_update_head_bob(delta)

func _get_target_speed() -> float:
	if is_reloading:
		return RELOAD_SPEED
	elif Input.is_action_pressed("sprint") and !is_shooting:
		return SPRINT_SPEED
	else:
		return WALK_SPEED

func _apply_movement(direction: Vector3, delta: float):
	var lerp_speed = 10.0 if is_on_floor() else 8.0  # Better air control without being too floaty
	var stop_speed = 12.0 if is_on_floor() else 6.0   # Reasonable air deceleration
	
	if is_on_floor() and direction:
		is_moving = true
		velocity.x = lerp(velocity.x, direction.x * speed, delta * lerp_speed)
		velocity.z = lerp(velocity.z, direction.z * speed, delta * lerp_speed)
	elif direction:
		# Maintain horizontal momentum while jumping - use current speed, not target speed
		var current_horizontal_speed = Vector2(velocity.x, velocity.z).length()
		var target_horizontal_speed = max(current_horizontal_speed, speed * 0.9)  # Preserve momentum
		var normalized_direction = Vector2(direction.x, direction.z).normalized()
		
		velocity.x = lerp(velocity.x, normalized_direction.x * target_horizontal_speed, delta * lerp_speed)
		velocity.z = lerp(velocity.z, normalized_direction.y * target_horizontal_speed, delta * lerp_speed)
	else:
		is_moving = false
		velocity.x = lerp(velocity.x, 0.0, delta * stop_speed)
		velocity.z = lerp(velocity.z, 0.0, delta * stop_speed)

# ========== VISUAL EFFECTS ==========
func _update_fov(delta: float):
	var target_fov = BASE_FOV
	if Input.is_action_pressed("sprint") and is_moving and !is_shooting and !is_reloading:
		target_fov = BASE_FOV + 15.0
	elif is_moving:
		target_fov = BASE_FOV + 5.0
	camera.fov = lerp(camera.fov, target_fov, delta * 4.0)

func _update_head_bob(delta: float):
	t_bob += delta * velocity.length() * float(is_on_floor())
	# Uncomment to enable head bobbing:
	# camera.transform.origin = Vector3(cos(t_bob * BOB_FREQ / 2) * BOB_AMP, sin(t_bob * BOB_FREQ) * BOB_AMP, 0)

# ========== IMPROVED ANIMATION SYSTEM ==========
func _update_states(delta: float):
	if is_reloading:
		_update_reload_progress()
	_handle_movement_animation()

func _handle_movement_animation():
	# Handle gun animations
	if CURRENT_ANIMATION_MODE == ANIMATION_MODE.GUN_ONLY or CURRENT_ANIMATION_MODE == ANIMATION_MODE.BOTH:
		_handle_gun_animation()
	
	# Handle character animations
	if CURRENT_ANIMATION_MODE == ANIMATION_MODE.CHARACTER_ONLY or CURRENT_ANIMATION_MODE == ANIMATION_MODE.BOTH:
		_handle_character_animation()

func _handle_gun_animation():
	if not gun_anim:
		return
		
	if is_reloading or (gun_anim.current_animation == GUN_SHOOT_ANIM and gun_anim.is_playing()):
		return
	
	var target_anim = _get_gun_animation()
	var target_speed = _get_animation_speed(target_anim)
	
	if current_movement_anim != target_anim or !gun_anim.is_playing():
		if gun_anim.has_animation(target_anim):
			gun_anim.play(target_anim)
			gun_anim.speed_scale = target_speed
			current_movement_anim = target_anim
		else:
			print("Warning: Gun animation '", target_anim, "' not found!")

func _handle_character_animation():
	if not character_anim:
		return
	
	# Don't override special animations
	if is_reloading or is_shooting:
		return
	
	var target_anim = _get_character_animation()
	
	if current_character_anim != target_anim or !character_anim.is_playing():
		if character_anim.has_animation(target_anim):
			character_anim.play(target_anim)
			current_character_anim = target_anim
		else:
			print("Warning: Character animation '", target_anim, "' not found!")

func _get_gun_animation() -> String:
	if !is_moving:
		return GUN_IDLE_ANIM
	elif _can_sprint():
		return GUN_RUN_ANIM
	else:
		return GUN_WALK_ANIM

func _get_character_animation() -> String:
	if !is_moving:
		return CHAR_IDLE_ANIM
	elif _can_sprint():
		return CHAR_RUN_ANIM
	else:
		return CHAR_WALK_ANIM

func _get_animation_speed(anim_name: String) -> float:
	match anim_name:
		GUN_RUN_ANIM: return RUN_ANIM_SPEED
		GUN_WALK_ANIM: return WALK_ANIM_SPEED
		_: return 1.0

func _can_sprint() -> bool:
	return Input.is_action_pressed("sprint") and !is_shooting and !is_reloading

# ========== COMBAT SYSTEM ==========
func _handle_shooting():
	if Input.is_action_pressed("shoot") and !is_reloading:
		is_shooting = true
		if current_ammo > 0:
			_fire_weapon()
		else:
			print("Out of ammo! Press R to reload.")
	else:
		is_shooting = false

func _fire_weapon():
	# Handle gun shooting animation
	if gun_anim and gun_anim.has_animation(GUN_SHOOT_ANIM):
		if gun_anim.is_playing() and gun_anim.current_animation == GUN_SHOOT_ANIM:
			return
		gun_anim.play(GUN_SHOOT_ANIM)
		gun_anim.speed_scale = SHOOT_ANIM_SPEED
	
	# Handle character shooting animation
	if character_anim and character_anim.has_animation(CHAR_SHOOT_ANIM):
		if CURRENT_ANIMATION_MODE == ANIMATION_MODE.CHARACTER_ONLY or CURRENT_ANIMATION_MODE == ANIMATION_MODE.BOTH:
			character_anim.play(CHAR_SHOOT_ANIM)
	
	_spawn_bullet()
	current_ammo -= 1
	_update_ammo_display()
	
	if current_ammo == 0 and reserve_ammo > 0:
		_reload()

func _spawn_bullet():
	var instance = bullet.instantiate()
	instance.position = gun_barrel.global_position
	instance.transform.basis = gun_barrel.global_transform.basis
	get_parent().add_child(instance)

func _handle_reload_input():
	if Input.is_action_just_pressed("reload") and !is_reloading:
		if current_ammo < max_ammo and reserve_ammo > 0:
			_reload()
		elif reserve_ammo == 0:
			print("No reserve ammo left!")
		elif current_ammo == max_ammo:
			print("Magazine already full!")

# ========== RELOAD SYSTEM ==========
func _reload():
	is_reloading = true
	reload_start_time = Time.get_ticks_msec() / 1000.0
	
	if reload_bar:
		reload_bar.visible = true
		reload_bar.text = "RELOADING [          ]"
	
	# Play gun reload animation
	if gun_anim and gun_anim.has_animation(GUN_RELOAD_ANIM):
		gun_anim.play(GUN_RELOAD_ANIM)
		gun_anim.speed_scale = RELOAD_ANIM_SPEED
	
	# Play character reload animation
	if character_anim and character_anim.has_animation(CHAR_RELOAD_ANIM):
		if CURRENT_ANIMATION_MODE == ANIMATION_MODE.CHARACTER_ONLY or CURRENT_ANIMATION_MODE == ANIMATION_MODE.BOTH:
			character_anim.play(CHAR_RELOAD_ANIM)
	
	current_movement_anim = ""
	current_character_anim = ""
	
	await get_tree().create_timer(RELOAD_TIME).timeout
	_complete_reload()

func _complete_reload():
	var bullets_needed = max_ammo - current_ammo
	var bullets_to_add = min(bullets_needed, reserve_ammo)
	
	current_ammo += bullets_to_add
	reserve_ammo -= bullets_to_add
	is_reloading = false
	
	if reload_bar:
		reload_bar.visible = false
	
	_update_ammo_display()
	_handle_movement_animation()

func _update_reload_progress():
	if not reload_bar:
		return
	
	var elapsed = (Time.get_ticks_msec() / 1000.0) - reload_start_time
	var progress = clamp(elapsed / RELOAD_TIME, 0.0, 1.0)
	var filled = int(progress * 10)
	
	# Build progress bar from left to right, anchored on left
	var bar_text = "RELOADING ["
	for i in range(10):
		bar_text += "█" if i < filled else " "
	bar_text += "]"
	
	reload_bar.text = bar_text
	
	# Force LEFT alignment so it stays anchored on the left and extends right
	if reload_bar.has_method("set_horizontal_alignment"):
		reload_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

# ========== UI SYSTEM ==========
func _update_ammo_display():
	if ammo_label:
		ammo_label.text = "AMMO:\t%d/%d" % [current_ammo, reserve_ammo]

func add_ammo(amount: int):
	reserve_ammo += amount
	_update_ammo_display()
	print("Picked up %d bullets!" % amount)
