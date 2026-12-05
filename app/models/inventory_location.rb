# frozen_string_literal: true

class InventoryLocation < ApplicationRecord
  # ============================================
  # HIERARCHICAL RELATIONSHIPS
  # ============================================
  belongs_to :parent, class_name: 'InventoryLocation', optional: true
  has_many :children, class_name: 'InventoryLocation', foreign_key: :parent_id, dependent: :destroy
  has_many :inventories

  # ============================================
  # LOCATION TYPES (now configurable via LocationType model)
  # ============================================
  # Legacy constants kept for backward compatibility during migration
  LOCATION_TYPES = %w[
    warehouse
    zone
    section
    aisle
    rack
    shelf
    level
    bin
    position
  ].freeze

  LOCATION_TYPE_NAMES = {
    'warehouse' => 'Bodega',
    'zone' => 'Zona',
    'section' => 'Sección',
    'aisle' => 'Pasillo',
    'rack' => 'Estante',
    'shelf' => 'Anaquel',
    'level' => 'Nivel',
    'bin' => 'Contenedor',
    'position' => 'Posición'
  }.freeze

  # ============================================
  # VALIDATIONS
  # ============================================
  validates :name, presence: true, length: { maximum: 100 }
  validates :code, presence: true, uniqueness: { case_sensitive: false }, length: { maximum: 50 }
  validates :location_type, presence: true
  validate :location_type_must_be_valid
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true

  # Prevent circular references
  validate :parent_cannot_be_self
  validate :parent_cannot_be_descendant
  validate :receiving_must_be_leaf
  validate :parent_cannot_be_receiving

  # ============================================
  # CALLBACKS
  # ============================================
  before_validation :generate_code, on: :create, if: -> { code.blank? }
  before_save :update_depth
  before_save :release_previous_receiving, if: -> { receiving? && will_save_change_to_receiving? }
  after_save :update_path_cache
  after_save :update_children_path_cache, if: :saved_change_to_name?

  # ============================================
  # SCOPES
  # ============================================
  scope :active, -> { where(active: true) }

  # Ubicación de recepción vigente: activa y final. Si no hay una configurada
  # (o quedó inactiva), las piezas recibidas siguen llegando sin ubicación.
  def self.receiving_location
    location = active.find_by(receiving: true)
    location if location&.leaf?
  end
  scope :roots, -> { where(parent_id: nil) }
  scope :by_type, ->(type) { where(location_type: type) }
  scope :ordered, -> { order(:position, :name) }
  scope :with_children_count, lambda {
    left_joins(:children)
      .group(:id)
      .select('inventory_locations.*, COUNT(children_inventory_locations.id) as children_count')
  }

  # ============================================
  # INSTANCE METHODS
  # ============================================

  # Get all ancestors from root to parent
  def ancestors
    return [] if parent_id.nil?

    ancestors_list = []
    current = parent
    while current
      ancestors_list.unshift(current)
      current = current.parent
    end
    ancestors_list
  end

  # Get all descendants (children, grandchildren, etc.)
  def descendants
    children.flat_map { |child| [child] + child.descendants }
  end

  # Full path as array of locations
  def path
    ancestors + [self]
  end

  # Full path as string (uses cached value for performance)
  def full_path
    path_cache.presence || path.map(&:name).join(' > ')
  end

  # Human-readable type name
  def type_name
    LocationType.name_for(location_type)
  end

  # Type color for badges
  def type_color
    LocationType.color_for(location_type)
  end

  # Type icon
  def type_icon
    LocationType.icon_for(location_type)
  end

  # Display name with type
  def display_name
    "#{type_name}: #{name}"
  end

  # Check if this location is a root (no parent)
  def root?
    parent_id.nil?
  end

  # Check if this location has children
  def has_children?
    children.any? # Uses loaded association if eager loaded
  end

  # Check if this location is a leaf (no children)
  def leaf?
    !has_children?
  end

  # Calculate total inventory count including all descendants
  # Uses pre-loaded counts hash to avoid N+1 queries
  def total_inventory_count(counts_hash)
    count = counts_hash[id] || 0
    children.each { |child| count += child.total_inventory_count(counts_hash) }
    count
  end

  # Calculate total inventory cost including all descendants
  # Uses pre-loaded costs hash to avoid N+1 queries
  def total_inventory_cost(costs_hash)
    cost = costs_hash[id] || 0
    children.each { |child| cost += child.total_inventory_cost(costs_hash) }
    cost
  end

  # Get siblings (other children of same parent)
  def siblings
    if parent_id
      parent.children.where.not(id: id)
    else
      self.class.roots.where.not(id: id)
    end
  end

  # Move position within siblings
  def move_to(new_position)
    update(position: new_position)
  end

  # Suggested child types based on current type
  def suggested_child_types
    all_types = LocationType.active.ordered.pluck(:code)
    current_index = all_types.index(location_type) || -1
    all_types[(current_index + 1)..]
  end

  # ============================================
  # CLASS METHODS
  # ============================================

  # Get all valid type codes (dynamic)
  def self.valid_type_codes
    LocationType.valid_codes
  end

  # Get type options for forms
  def self.type_options_for_select
    LocationType.options_for_select
  end

  # Build a nested tree structure for UI
  def self.tree(scope = active.ordered)
    scope.roots.ordered.map { |root| build_tree_node(root, scope) }
  end

  def self.build_tree_node(location, scope)
    {
      id: location.id,
      name: location.name,
      code: location.code,
      type: location.location_type,
      type_name: location.type_name,
      depth: location.depth,
      active: location.active,
      children: location.children.ordered.map { |child| build_tree_node(child, scope) }
    }
  end

  # Flat list with indentation for select dropdowns
  def self.nested_options(scope = active.ordered)
    result = []
    scope.roots.ordered.each do |root|
      add_nested_options(root, result, 0)
    end
    result
  end

  def self.add_nested_options(location, result, depth)
    prefix = '—' * depth
    label = depth.positive? ? "#{prefix} #{location.name}" : location.name
    result << [label, location.id]
    location.children.ordered.each do |child|
      add_nested_options(child, result, depth + 1)
    end
  end

  private

  def generate_code
    base = name.to_s.parameterize.upcase.first(10)
    base = location_type.to_s.first(3).upcase if base.blank?
    base = 'LOC' if base.blank?

    # Add parent code prefix if has parent
    prefix = parent&.code.present? ? "#{parent.code}-" : ''

    # Find unique code
    candidate = "#{prefix}#{base}"
    counter = 1
    while self.class.exists?(code: candidate)
      candidate = "#{prefix}#{base}-#{counter}"
      counter += 1
    end
    self.code = candidate
  end

  def update_depth
    self.depth = parent ? parent.depth + 1 : 0
  end

  def update_path_cache
    new_path = full_path
    update_column(:path_cache, new_path) if path_cache != new_path
  end

  def update_children_path_cache
    children.find_each(&:save) # Triggers path_cache update recursively
  end

  def parent_cannot_be_self
    return unless id.present? && parent_id.present?

    errors.add(:parent_id, 'no puede ser la misma ubicación') if parent_id == id
  end

  def parent_cannot_be_descendant
    return unless parent_id.present? && id.present?

    return unless descendants.map(&:id).include?(parent_id)

    errors.add(:parent_id, 'no puede ser un descendiente de esta ubicación')
  end

  def location_type_must_be_valid
    return if location_type.blank?

    # Check against dynamic LocationType if table exists, otherwise use legacy constants
    valid_types = if LocationType.table_exists?
                    LocationType.pluck(:code)
                  else
                    LOCATION_TYPES
                  end

    return if valid_types.include?(location_type)

    errors.add(:location_type, "no es un tipo válido. Tipos válidos: #{valid_types.join(', ')}")
  end

  # Sólo puede haber una recepción: marcar otra libera la anterior en lugar de
  # chocar contra el índice único.
  def release_previous_receiving
    self.class.where(receiving: true).where.not(id: id).update_all(receiving: false, updated_at: Time.current)
  end

  def receiving_must_be_leaf
    return unless receiving? && persisted? && children.exists?

    errors.add(:receiving, 'sólo puede marcarse en una ubicación sin sububicaciones')
  end

  def parent_cannot_be_receiving
    return unless parent&.receiving?

    errors.add(:parent_id, 'no puede ser la ubicación de recepción')
  end
end
