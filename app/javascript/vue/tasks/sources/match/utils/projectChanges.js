// The Sources added to (or removed from) the project in the task since
// matching last ran: a Map of Source id => { inProject, projectSourceId },
// kept by app.vue.

// Whether `source` ({ id, in_project }, as the server sent it) is in the
// project now, changes in the task included.
export function isInProject(source, projectChanges) {
  const change = projectChanges.get(source.id)
  return change ? change.inProject : source.in_project !== false
}

// The id of `source`'s ProjectSource now, to remove it; undefined when it's
// not in the project.
export function projectSourceIdOf(source, projectChanges) {
  const change = projectChanges.get(source.id)
  return change ? change.projectSourceId : source.project_source_id ?? undefined
}
