require "test_helper"

class TypeTest < ActiveSupport::TestCase
  test "valid type" do
    type = Type.new(name: "Grocery")
    assert type.valid?
  end

  test "invalid without name" do
    type = Type.new(name: nil)
    assert_not type.valid?
    assert type.errors[:name].any?
  end

  test "name max length is 70" do
    type = Type.new(name: "a" * 71)
    assert_not type.valid?
    assert type.errors[:name].any?
  end

  test "description max length is 4000" do
    type = Type.new(name: "Valid", description: "x" * 4001)
    assert_not type.valid?
    assert type.errors[:description].any?
  end

  test "after_save sets master_type_id to self when blank" do
    type = Type.create!(name: "Standalone Type")
    assert_equal type.id, type.master_type_id
  end

  test "master_type_id is preserved when explicitly set" do
    master = types(:one)
    child = Type.create!(name: "Child Type", master_type_id: master.id)
    assert_equal master.id, child.master_type_id
  end

  test "has many synonyms" do
    master = types(:one)
    assert_respond_to master, :synonyms
    assert_kind_of Type, master.synonyms.first
  end

  test "belongs to master_type" do
    child = types(:two)
    assert_respond_to child, :master_type
  end

  test "has many movements" do
    type = types(:one)
    assert_respond_to type, :movements
    Movement.create!(from_account: accounts(:one), type: type, user: users(:one), amount: 10, date: Date.new(2016, 6, 15))
    assert type.movements.count >= 1
  end
end
