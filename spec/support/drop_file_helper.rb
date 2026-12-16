# Drops a file on the element matching `selector`, as a user dragging it
# from their desktop would (Capybara can't drag files in): its content, or,
# for a size check, a file that reports `size` bytes without holding them
# (anything read from it is empty).
module DropFileHelper
  def drop_file(selector, name:, content: nil, size: nil)
    page.execute_script(<<~JS, selector, name, content, size)
      const [selector, name, content, size] = arguments
      const file = new File([content ?? ''], name)
      if (size !== null) Object.defineProperty(file, 'size', { value: size })
      const dataTransfer = new DataTransfer()
      dataTransfer.items.add(file)
      document.querySelector(selector).dispatchEvent(
        new DragEvent('drop', { dataTransfer, bubbles: true, cancelable: true })
      )
    JS
  end
end

RSpec.configure { |config| config.include DropFileHelper, type: :feature }
