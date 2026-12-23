# Third-party data

`Resources/adult.txt` is the domain list of the `porn` extension of
[StevenBlack/hosts](https://github.com/StevenBlack/hosts), reduced to the most visited sites, plus the language and mobile subdomains of the sites in `Resources/adult-popular.txt`.
Which sites are the most visited comes from the [Tranco](https://tranco-list.eu) ranking; the ranking itself is not part of Mast.
Refresh it with `./scripts/update-adult-list.sh`.

That project merges several upstream lists, credited in its
[`extensions/porn`](https://github.com/StevenBlack/hosts/tree/master/extensions/porn) folder.
One of them, [tiuxo/hosts](https://github.com/tiuxo/hosts), is licensed under CC BY 4.0.

License of StevenBlack/hosts:

```
The MIT License (MIT)

Copyright © 2026 Steven Black

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the “Software”), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies
of the Software, and to permit persons to whom the Software is furnished to do
so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```
