function idx = column_sort_order(key, direction)
%COLUMN_SORT_ORDER Row order of one column, by its values as they stand.
% Blanks are treated as missing, and missing values are last whichever way the
% column runs. The order is stable.
%
% See also CATALOGSORTORDER, ONCATALOGDISPLAYCHANGED.

if isstring(key)
    key(key == "") = missing;
end

% Sorted through a one-variable table rather than through SORT so the ordering
% is documented as stable and MissingPlacement is available for every type the
% catalog holds.
[~, idx] = sortrows(table(key), 1, direction, MissingPlacement = "last");

end
