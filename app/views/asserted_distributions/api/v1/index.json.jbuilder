if extend_response_with('taxonomy')
  # Only Otu objects have taxon_name; the preloader skips other object types
  @asserted_distributions = @asserted_distributions
    .preload(asserted_distribution_object: { taxon_name: :valid_taxon_name })
end

json.array!(@asserted_distributions) do |asserted_distribution|
  json.partial! '/asserted_distributions/api/v1/attributes', asserted_distribution: asserted_distribution
end
