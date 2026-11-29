# property_evaluator.nas
# Evaluates <condition> and <expression> property nodes.

# Evaluates a table expression using linear interpolation.
var _evalTable = func(x, entries) {
    var n = size(entries);
    if (n == 0) return 0;
    if (x <= entries[0].ind) return entries[0].dep;
    if (x >= entries[n - 1].ind) return entries[n - 1].dep;

    for (var i = 0; i < n - 1; i += 1) {
        var e0 = entries[i];
        var e1 = entries[i + 1];
        if (x <= e1.ind) {
            var span = e1.ind - e0.ind;
            if (span == 0) return e0.dep;
            return e0.dep + (x - e0.ind) / span * (e1.dep - e0.dep);
        }
    }
    return entries[n - 1].dep;
};

# Evaluates the child node at the given index.
var _evalChild = func(node, idx) {
    var children = node.getChildren();
    if (idx >= size(children)) {
        die("evalExpr(): missing child at index " ~ idx ~ " in <" ~ node.getName() ~ ">");
    }
    return evalExpr(children[idx]);
};

# Recursively evaluates an SGExpression node and returns a numeric value.
var evalExpr = func(node) {
    var name = node.getName();

    if (name == "value") {
        var v = num(node.getValue());
        return v == nil ? 0 : v;
    } elsif (name == "property") {
        var path = node.getValue();
        if (path == nil) return 0;
        var v = num(getprop(path));
        return v == nil ? 0 : v;
    } elsif (name == "expression") {
        var children = node.getChildren();
        return size(children) > 0 ? evalExpr(children[0]) : 0;
    } elsif (name == "abs" or name == "fabs") {
        return math.abs(_evalChild(node, 0));
    } elsif (name == "acos") {
        return math.acos(_evalChild(node, 0));
    } elsif (name == "asin") {
        return math.asin(_evalChild(node, 0));
    } elsif (name == "atan") {
        return math.atan2(_evalChild(node, 0), 1);
    } elsif (name == "atan2") {
        return math.atan2(_evalChild(node, 0), _evalChild(node, 1));
    } elsif (name == "ceil") {
        return math.ceil(_evalChild(node, 0));
    } elsif (name == "cos") {
        return math.cos(_evalChild(node, 0));
    } elsif (name == "cosh") {
        var x = _evalChild(node, 0);
        return (math.exp(x) + math.exp(-x)) * 0.5;
    } elsif (name == "sin") {
        return math.sin(_evalChild(node, 0));
    } elsif (name == "sinh") {
        var x = _evalChild(node, 0);
        return (math.exp(x) - math.exp(-x)) * 0.5;
    } elsif (name == "tan") {
        return math.tan(_evalChild(node, 0));
    } elsif (name == "tanh") {
        var x = _evalChild(node, 0);
        if (x > 20) return 1;
        if (x < -20) return -1;
        var e2x = math.exp(2 * x);
        return (e2x - 1) / (e2x + 1);
    } elsif (name == "exp") {
        return math.exp(_evalChild(node, 0));
    } elsif (name == "floor") {
        return math.floor(_evalChild(node, 0));
    } elsif (name == "log") {
        return math.ln(_evalChild(node, 0));
    } elsif (name == "log10") {
        return math.log10(_evalChild(node, 0));
    } elsif (name == "sqr") {
        var x = _evalChild(node, 0);
        return x * x;
    } elsif (name == "sqrt") {
        return math.sqrt(_evalChild(node, 0));
    } elsif (name == "rad2deg") {
        return _evalChild(node, 0) * R2D;
    } elsif (name == "deg2rad") {
        return _evalChild(node, 0) * D2R;
    } elsif (name == "div") {
        return _evalChild(node, 0) / _evalChild(node, 1);
    } elsif (name == "mod") {
        return math.fmod(_evalChild(node, 0), _evalChild(node, 1));
    } elsif (name == "pow") {
        return math.pow(_evalChild(node, 0), _evalChild(node, 1));
    } elsif (name == "sum") {
        var res = 0;
        foreach (var c; node.getChildren()) {
            res += evalExpr(c);
        }
        return res;
    } elsif (name == "product" or name == "prod") {
        var children = node.getChildren();
        if (size(children) == 0) return 0;
        var res = 1;
        foreach (var c; children) {
            res *= evalExpr(c);
        }
        return res;
    } elsif (name == "difference" or name == "dif") {
        var children = node.getChildren();
        if (size(children) == 0) return 0;
        var res = evalExpr(children[0]);
        for (var i = 1; i < size(children); i += 1) {
            res -= evalExpr(children[i]);
        }
        return res;
    } elsif (name == "min") {
        var children = node.getChildren();
        if (size(children) == 0) return 0;
        var res = evalExpr(children[0]);
        for (var i = 1; i < size(children); i += 1) {
            var v = evalExpr(children[i]);
            if (v < res) res = v;
        }
        return res;
    } elsif (name == "max") {
        var children = node.getChildren();
        if (size(children) == 0) return 0;
        var res = evalExpr(children[0]);
        for (var i = 1; i < size(children); i += 1) {
            var v = evalExpr(children[i]);
            if (v > res) res = v;
        }
        return res;
    } elsif (name == "clip") {
        var clipMin = nil;
        var clipMax = nil;
        var val = 0;
        foreach (var c; node.getChildren()) {
            var cname = c.getName();
            if (cname == "clipMin") {
                clipMin = num(c.getValue());
            } elsif (cname == "clipMax") {
                clipMax = num(c.getValue());
            } else {
                val = evalExpr(c);
            }
        }
        if (clipMin != nil and val < clipMin) val = clipMin;
        if (clipMax != nil and val > clipMax) val = clipMax;
        return val;
    } elsif (name == "table") {
        var input_val = 0;
        var entries = [];
        foreach (var c; node.getChildren()) {
            if (c.getName() == "entry") {
                var ind_node = c.getNode("ind");
                var dep_node = c.getNode("dep");
                if (ind_node != nil and dep_node != nil) {
                    var ind = num(ind_node.getValue()) ?? 0;
                    var dep = num(dep_node.getValue()) ?? 0;
                    append(entries, { ind: ind, dep: dep });
                }
            } else {
                input_val = evalExpr(c);
            }
        }
        return _evalTable(input_val, entries);
    }

    die("evalExpr(): unsupported expression element <" ~ name ~ ">");
};

# Resolves a comparison operand (<property>, <value>, or <expression>).
var _evalOperand = func(node) {
    var name = node.getName();
    if (name == "expression") {
        var children = node.getChildren();
        return size(children) > 0 ? evalExpr(children[0]) : 0;
    } elsif (name == "property") {
        var path = node.getValue();
        if (path == nil) return nil;
        var pnode = props.globals.getNode(path);
        return pnode != nil ? pnode.getValue() : nil;
    } elsif (name == "value") {
        return node.getValue();
    }
    return evalExpr(node);
};

# Evaluates a binary comparison condition element.
var _evalComparison = func(node, op) {
    var children = node.getChildren();
    if (size(children) < 2) {
        die("evalCond(): <" ~ op ~ "> requires 2 operands");
    }

    var lhs_node = children[0];
    var rhs_node = children[1];
    # Ensure <property> is evaluated as LHS when paired with a preceding <value>
    if (lhs_node.getName() == "value" and rhs_node.getName() == "property") {
        lhs_node = children[1];
        rhs_node = children[0];
    }

    var lhs = _evalOperand(lhs_node);
    var rhs = _evalOperand(rhs_node);

    var nr = num(rhs);
    if (lhs == nil) lhs = (nr != nil) ? 0 : "";
    var nl = num(lhs);
    if (rhs == nil) rhs = (nl != nil) ? 0 : "";
    nr = num(rhs);

    # Allow boolean strings ("true"/"false") to compare against numeric/bool values
    if (nl != nil and nr == nil) {
        if (rhs == "true") nr = 1;
        elsif (rhs == "false") nr = 0;
    } elsif (nr != nil and nl == nil) {
        if (lhs == "true") nl = 1;
        elsif (lhs == "false") nl = 0;
    }

    if (nl != nil and nr != nil) {
        if (op == "equals") return nl == nr ? 1 : 0;
        if (op == "not-equals") return nl != nr ? 1 : 0;
        if (op == "less-than") return nl < nr ? 1 : 0;
        if (op == "greater-than") return nl > nr ? 1 : 0;
        if (op == "less-than-equals") return nl <= nr ? 1 : 0;
        if (op == "greater-than-equals") return nl >= nr ? 1 : 0;
    }

    var sl = lhs ~ "";
    var sr = rhs ~ "";
    var c = cmp(sl, sr);
    if (op == "equals") return c == 0 ? 1 : 0;
    if (op == "not-equals") return c != 0 ? 1 : 0;
    if (op == "less-than") return c < 0 ? 1 : 0;
    if (op == "greater-than") return c > 0 ? 1 : 0;
    if (op == "less-than-equals") return c <= 0 ? 1 : 0;
    if (op == "greater-than-equals") return c >= 0 ? 1 : 0;

    return 0;
};

# Recursively evaluates a <condition> tree (supports nested <expression> elements) and returns 1 or 0.
var evalCond = func(node) {
    if (node == nil) return 0;
    var name = node.getName();

    if (name == "condition" or name == "and") {
        foreach (var c; node.getChildren()) {
            if (!evalCond(c)) return 0;
        }
        return 1;
    } elsif (name == "or") {
        foreach (var c; node.getChildren()) {
            if (evalCond(c)) return 1;
        }
        return 0;
    } elsif (name == "not") {
        # Logical inverse of <and>
        foreach (var c; node.getChildren()) {
            if (!evalCond(c)) return 1;
        }
        return 0;
    } elsif (name == "true") {
        return 1;
    } elsif (name == "false") {
        return 0;
    } elsif (name == "property") {
        var path = node.getValue();
        if (path == nil) return 0;
        var pnode = props.globals.getNode(path);
        return pnode != nil ? (pnode.getBoolValue() ? 1 : 0) : 0;
    } elsif (name == "equals" or name == "not-equals" or
             name == "less-than" or name == "greater-than" or
             name == "less-than-equals" or name == "greater-than-equals") {
        return _evalComparison(node, name);
    }

    die("evalCond(): unsupported condition element <" ~ name ~ ">");
};

# Evaluates a <condition> or <expression> node and writes the result directly into it.
var evaluateProperty = func(node) {
    if (node == nil) return;

    # Normalize path strings or raw C++ prop ghosts into a props.Node
    if (typeof(node) == "scalar") {
        node = props.getNode(node);
    } elsif (typeof(node) == "ghost") {
        node = props.wrapNode(node);
    }

    if (node == nil or !isa(node, props.Node)) {
        die("evaluateProperty(): expected a props.Node, ghost, or property path");
    }

    var name = node.getName();
    if (name == "condition") {
        node.setBoolValue(evalCond(node));
    } elsif (name == "expression") {
        var children = node.getChildren();
        var result = size(children) > 0 ? evalExpr(children[0]) : 0;
        node.setDoubleValue(result);
    } else {
        die("evaluateProperty(): unsupported node <" ~ name ~ ">; expected <condition> or <expression>");
    }
};
