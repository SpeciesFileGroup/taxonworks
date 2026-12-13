# Nested preloads through the polymorphic object skip object types that
# lack the nested association (e.g. BiologicalAssociation has no taxon_name).
if extend_response_with('taxonomy')
  @asserted_distributions =
    @asserted_distributions.includes(asserted_distribution_object: :taxon_name)
elsif extend_response_with('asserted_distribution_object')
  @asserted_distributions =
    @asserted_distributions.includes(:asserted_distribution_object)
end

if extend_response_with('asserted_distribution_shape')
  @asserted_distributions =
    @asserted_distributions.includes(:asserted_distribution_shape)
end

if extend_response_with('citations')
  @asserted_distributions =
    @asserted_distributions.includes(:citations)
end

json.array!(@asserted_distributions) do |asserted_distribution|
  json.partial! '/asserted_distributions/attributes', asserted_distribution: asserted_distribution
end
