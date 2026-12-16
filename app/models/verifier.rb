# The (Role) person who is asserting that the data/properties/attributes of the Thing in question are correct, i.e. actionable in a useful [hopefully] scientific endeavour,
# according to their broader mental model and understanding of how those data/properties/attributes came to exist.
#
# Role::ProjectRole is correct, Verifiers are only applicable to Project level data.
#
class Verifier < Role::ProjectRole
  validate :not_community_or_application

  def self.human_name
    'Verifier'
  end

  def not_community_or_application
    errors.add(:base, "not allowed on #{self.class.name}") if role_object.is_community? || role_object.is_application_data?
  end
end
