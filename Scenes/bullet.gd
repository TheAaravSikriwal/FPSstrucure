extends Node3D

const SPEED = 100.0  # Fast bullet speed - no tunneling issues!
@onready var mesh = $MeshInstance3D
@onready var particles = $GPUParticles3D

func _ready():
	# Auto-delete bullet after 5 seconds if it doesn't hit anything
	get_tree().create_timer(5.0).timeout.connect(queue_free)

func _physics_process(delta):
	# Get the 3D space state for raycasting
	var space_state = get_world_3d().direct_space_state
	var from = global_position
	var to = from + transform.basis * Vector3(0, 0, -SPEED * delta)
	
	# Create raycast query
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1  # Adjust this to match your wall's collision layer
	query.collide_with_bodies = true
	query.collide_with_areas = false
	
	# Perform the raycast
	var result = space_state.intersect_ray(query)
	
	if result:
		# Hit something!
		global_position = result.position
		_on_hit(result)
	else:
		# No collision - move normally
		position += transform.basis * Vector3(0, 0, -SPEED * delta)

func _on_hit(collision_result):
	# Handle bullet hit
	mesh.visible = false
	
	if particles:
		particles.emitting = true
		particles.global_position = collision_result.position
	
	# You can add more hit effects here:
	# - Damage to hit object
	# - Sound effects
	# - Decals
	# - etc.
	
	# Wait for particle effect then delete bullet
	await get_tree().create_timer(1.0).timeout
	queue_free()

func _on_timer_timeout() -> void:
	# Backup cleanup function
	queue_free()
