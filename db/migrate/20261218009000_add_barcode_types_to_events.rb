class AddBarcodeTypesToEvents < ActiveRecord::Migration[8.2]
  def change
    add_column :events, :checklist_barcode_type, :string, null: false, default: "code128"
    add_column :events, :luggage_barcode_type, :string, null: false, default: "datamatrix"
  end
end
