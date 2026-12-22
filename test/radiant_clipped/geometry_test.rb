require "minitest/autorun"
require "radiant_clipped/geometry"

# From the old geometry_transformation_spec, and the sizes the sites use.
class GeometryTest < Minitest::Test
  def result(size, width, height) = RadiantClipped::Geometry.parse(size).result(width, height)

  def test_fits_inside
    assert_equal [300, 150], result("300x200", 1200, 600)
    assert_equal [300, 150], result("300x200", 100, 50)
    assert_equal [300, 150], result("300x", 1200, 600)
    assert_equal [300, 150], result("300", 1200, 600)
    assert_equal [300, 150], result("x150", 1200, 600)
  end

  def test_only_shrinks_or_only_enlarges
    assert_equal [300, 150], result("300x200>", 1200, 600)
    assert_equal [100, 50], result("300x200>", 100, 50)
    assert_equal [1200, 600], result("300x200<", 1200, 600)
    assert_equal [300, 150], result("300x200<", 100, 50)
  end

  def test_crops_covers_and_scales
    assert_equal [100, 100], result("100x100#", 1200, 600)
    assert_equal [100, 100], result("100x100#", nil, nil)
    assert_equal [400, 200], result("300x200^", 1200, 600)
    assert_equal [300, 150], result("25%", 1200, 600)
    assert_equal [600, 300], result("180000@", 1200, 600)
    assert_equal [640, 480], result("640x480!", 1200, 600)
  end

  def test_never_less_than_a_pixel
    assert_equal [100, 1], result("100x100>", 5000, 3)
  end

  def test_unknown_sizes_and_no_size
    assert_nil result("300x200>", nil, nil)
    assert_equal [1200, 600], result("", 1200, 600)
    assert_equal [1200, 600], result("nonsense", 1200, 600)
  end
end
