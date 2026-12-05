# Code Organization

Our general approach to AR based models uses the pattern below.  Please use it.


  ```
  class Foo << ApplicationRecord

    # Include statements
    include Housekeeping

    # acts_as, has_ etc. includes
    acts_as_nested_set

    # If there are cached values to set they
    # must be set *after* commit (see "Cached values" below).
    after_commit :set_cached

    # Aliases

    # Class constants
    BLORF = 123

    # We do not use Class variables in ApplicationRecord subclasses
    # @@foo = 1  # NO

    # We do not use Globals (anywhere)
    $bar = 1 # NO

    # Instance variables
    attr_accessor :foo

    # Callbacks
    after_save :attack!

    # Associations, in order: belongs_to, has_one,has_many
    belongs_to :source
    has_one :creator
    has_many :bars

    # nested_attributes
    accepts_nested_attributes_for

    # Scopes, clustered by function
    scope :randum, -> {}

    # "Hard" Validations
    validates_presence_of :source

    # "Soft" Validations
    soft_validate(:sv_validate_parent_rank, set: :validate_parent_rank)

    # Getters/Setters for attr_ attributes
    def wings=(value)
      # ...
    end

    def wings
      # ...
    end

    # Class methods
    def self.swim!
      # ...
    end

    # Instance methods
    def walk!
      # ...
    end

    protected

    # Class methods
    def self.dive!
      # ...
    end

    # Instance methods
    def crawl
      # ...
    end

    # Callbacks
    def attack!
      #...
    end

    # Soft validation methods
    def sv_safe
      #...
    end

    # A manifest of all cache setting values.  Must be the only
    # method called to set all.
    def set_cached
      cached_method1
      cached_method2
    end

    # Cached setting methods must be isolated from set_cached
    def cached_method1
      # cache setting methods must not trigger ActiveRecord callbacks!
      update_column()
    end

  end
```

# Cached values
* Set cached values (`set_cached`, `cached_*` and cascades to other records) in `after_commit`, never in `after_save`.
  * `after_save` cascades run inside the open transaction. They re-run and repeat work when saves are nested or batched.
  * `after_destroy` may be required when the data needed is gone by commit. Treat each use as a candidate for a more refined path, and document why it is needed.
  * Legacy `after_save` cached callbacks exist (e.g. Source, Person, Citation). Migrate them when touching that code; do not add new ones.
* Specs that assert computed `cached_*` values are the correctness oracle and must not be edited to make a change pass. A change that alters a cached value is a bug unless the change to that value is the explicit intent of the work.
  * Specs that do not compare computed cached values (e.g. those asserting reload order, query counts or other incidental behavior) may be edited.

# Naming methods and variables
* See `[/ARCHITECTURE.md](/ARCHITECTURE.md)`
* There is one exception to above, soft validation tests and fixes are prefixed with `sv_`

# Commenting code
* Do not leave commented out code for reminders etc. after test pass. We can use past commits to look up past work.
* Prefer inline commenting rather than begin/end
* Use uppercase `TODO` when referencing
* Do not use comments to define sections, rather organize code consistently as above

# AR overrides
* Patching AR methods is discouraged and extremely rare!
* We've patched three AR methods:
  * `find_or_create_by`
  * `find_or_create_by!`
  * `find_or_initialize_by`
so that the current `project_id` is injected into their parameters when any of them is called on a model that has a project id (see [`Housekeeping::Projects`](../../lib/housekeeping/projects.rb)).

# The "Object graph" task
* Unlike most cross-cutting behavior, this is *not* wired up automatically by including a concern - a new model is invisible to it unless explicitly added.
* `GraphHelper#object_graph` (`app/helpers/graph_helper.rb`) dispatches on `object.class.base_class.name` in a hardcoded `case` statement to a per-model `*_graph` builder method (e.g. `otu_graph`, `collecting_event_graph`). A model with no case just falls through to a lone node (plus citations/identifiers) - no edges to its associations.
* `GRAPH_ENTRY_POINTS` (declared on some models, e.g. `Otu::GRAPH_ENTRY_POINTS`) is unrelated - it only feeds the "Quick forms" radial's annotator slice counts (`/graph/:global_id/metadata`), not the Object graph visualization.
* When adding a model whose records should appear connected in the Object graph, add a `case` branch and a `<model>_graph` method in `GraphHelper`.