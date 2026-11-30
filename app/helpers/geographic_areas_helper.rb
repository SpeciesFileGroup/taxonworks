module GeographicAreasHelper

  def geographic_area_tag(geographic_area)
    return nil if geographic_area.nil?
    geographic_area.name
  end

  def label_for_geographic_area(geographic_area)
    return nil if geographic_area.nil?
    geographic_area.name
  end

  def geographic_area_autocomplete_tag(geographic_area, term, mark = true)
    return nil if geographic_area.nil?
    s = (mark ? mark_tag(geographic_area.name, term, html_safe: false) : geographic_area.name) + ' '

    s = [geographic_area&.parent&.parent&.name, geographic_area&.parent&.name, s].compact.join(': ').gsub('Earth: ', '')

    s += content_tag(:span, geographic_area.geographic_area_type.name, class: [:feedback, 'feedback-info', 'feedback-thin'])  unless geographic_area.geographic_area_type.nil?
    s += ' ' + (geographic_area.has_shape? ? content_tag(:span, 'has shape', class: [:feedback, 'feedback-success', 'feedback-thin']) : content_tag(:span, 'without shape', class: [:feedback, 'feedback-danger', 'feedback-thin']) )
    c = geographic_area.collecting_events.where(project_id: sessions_current_project_id).count + geographic_area.asserted_distributions.where(project_id: sessions_current_project_id).count
    s += ' ' + ( c > 0 ? content_tag(:span, "#{c.to_s}&nbsp;#{'use'.pluralize(c)}".html_safe, class: [:feedback, 'feedback-secondary', 'feedback-thin']) : '' )

    s.html_safe
  end

  def geographic_area_link(geographic_area, link_text = nil)
    return nil if geographic_area.nil?
    link_text ||= geographic_area.name
    link_to(link_text, geographic_area)
  end

  def geographic_areas_search_form
    render('/geographic_areas/quick_search_form')
  end

  def geographic_areas_link_list_tag(geographic_areas)
    geographic_areas.collect { |ga| link_to(ga.name, ga) }.join(',')
  end

  def geographic_area_link_list(geographic_areas)
    content_tag(:ul) do
      geographic_areas.collect { |a| content_tag(:li, geographic_area_link(a)) }.join.html_safe
    end
  end

  # @param selected [String, nil] the data_origin to preselect
  def geographic_area_data_origin_select_tag(selected = nil)
    select_tag(
      :data_origin,
      options_for_select(
        GeographicArea.distinct.order(:data_origin).pluck(:data_origin),
        selected
      ),
      include_blank: true
    )
  end

end
