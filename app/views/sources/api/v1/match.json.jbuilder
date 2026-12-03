if @several
  json.array! @results.each_with_index.to_a do |(evaluation, candidates), index|
    json.index index
    json.partial! '/sources/api/v1/match_result',
      evaluation:, candidates:, in_project: @in_project
  end
else
  evaluation, candidates = @results.first
  json.partial! '/sources/api/v1/match_result',
    evaluation:, candidates:, in_project: @in_project
end
