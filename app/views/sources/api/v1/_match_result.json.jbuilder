# One citation's match: see SourcesController#api_match.
#   evaluation - its Match::Source::Evaluation
#   candidates - the candidates listed
#   in_project - whether to report in_project
json.status evaluation.status

if (match = evaluation.match)
  json.match do
    json.id match[:source].id
    json.cached match[:source].cached
  end
else
  json.match nil
end

json.parsed do
  json.extract! evaluation.input, :surnames, :first_author_initials, :year,
    :year_suffix, :volume, :first_page, :doi
end

json.candidates(candidates) do |c|
  json.id c[:source].id
  json.cached c[:source].cached
  json.checks evaluation.evaluation_of(c)[:checks]
  json.passes evaluation.passes?(c)
  json.in_project c[:in_project] if in_project
end
